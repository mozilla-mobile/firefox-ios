// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import WebDataTransfer

final class BrowserDataImportSessionTests: XCTestCase {
    private struct StreamError: Error {}

    func testRun_mixedRecords_succeeds() async throws {
        let result = try await run(stream([
            item("Safari", .unsupported),
            item("Safari", .unsupported),
            item(nil, .unsupported)
        ]))

        XCTAssertTrue(result.apiCompleted)
        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 0)
        XCTAssertEqual(result.sourceBrowserName, "Safari")
    }

    func testRun_emptyStream_succeeds() async throws {
        let result = try await run(stream([]))

        XCTAssertTrue(result.apiCompleted)
        XCTAssertEqual(result.outcome, .success)
        XCTAssertNil(result.sourceBrowserName)
    }

    func testRun_noSourceName_isNil() async throws {
        let result = try await run(stream([
            item(nil, .unsupported),
            item("  ", .unsupported)
        ]))

        XCTAssertNil(result.sourceBrowserName)
    }

    func testRun_sourceName_ignoresMissingAndBlankNames() async throws {
        let result = try await run(stream([
            item(nil, .unsupported),
            item("  ", .unsupported),
            item(" Chrome\n", .unsupported)
        ]))

        XCTAssertEqual(result.sourceBrowserName, "Chrome")
    }

    func testRun_differentSourceNames_isNil() async throws {
        let result = try await run(stream([
            item("Chrome", .unsupported),
            item(nil, .unsupported),
            item("Safari", .unsupported)
        ]))

        XCTAssertNil(result.sourceBrowserName)
        XCTAssertEqual(result.outcome, .success)
    }

    func testRun_sameSourceNameWithSurroundingWhitespace_isKept() async throws {
        let result = try await run(stream([
            item("Chrome", .unsupported),
            item(" Chrome ", .unsupported)
        ]))

        XCTAssertEqual(result.sourceBrowserName, "Chrome")
    }

    func testRun_errorBeforeAnyRecord_failsWithoutAPICompletion() async throws {
        let result = try await run(stream([], error: StreamError()))

        XCTAssertFalse(result.apiCompleted)
        XCTAssertEqual(result.outcome, .failure(.unknown))
    }

    func testRun_errorAfterRecords_usesGenericReason() async throws {
        let result = try await run(stream([item("Safari", .unsupported)], error: StreamError()))

        XCTAssertFalse(result.apiCompleted)
        XCTAssertEqual(result.outcome, .failure(.unknown))
        XCTAssertEqual(result.sourceBrowserName, "Safari")
    }

    func testRun_cancellationError_hasNoResultButKeepsReceivedBookmarks() async {
        let storage = RecordingBookmarkStorage()

        let result = await makeSession(storage: storage)
            .run(stream([item(nil, .bookmark(link("a", parent: nil)))], error: CancellationError()))

        XCTAssertNil(result)
        let calls = await storage.calls
        XCTAssertEqual(calls.count, 2)
    }

    func testRun_cancellationAfterFailure_stillHasNoResult() async {
        let result = await makeSession().run(stream([item(nil, .invalid)], error: CancellationError()))

        XCTAssertNil(result)
    }

    func testRun_cancelledTask_hasNoResult() async {
        let (records, continuation) = AsyncThrowingStream<BrowserDataImportItem, Error>.makeStream()
        let session = makeSession()
        let task = Task {
            await session.run(records)
        }
        continuation.yield(item("Safari", .unsupported))
        task.cancel()

        let result = await task.value

        XCTAssertNil(result)
    }

    func testRun_bookmarks_areSavedAfterAPICompletion() async throws {
        let storage = RecordingBookmarkStorage()
        let session = makeSession(storage: storage)

        let result = try await run(stream([
            item("Safari", .bookmark(link("a", parent: "f"))),
            item("Safari", .bookmark(BrowserTransferBookmark(
                sourceIdentifier: "f",
                parentIdentifier: nil,
                kind: .folder,
                title: "Folder"
            )))
        ]), session: session)

        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 2)
        let calls = await storage.calls
        XCTAssertEqual(calls.first, .container(id: "id1"))
    }

    func testRun_bookmarksBeforeStreamError_areKeptAndImportFails() async throws {
        let storage = RecordingBookmarkStorage()

        let result = try await run(
            stream([item(nil, .bookmark(link("a", parent: nil)))], error: StreamError()),
            session: makeSession(storage: storage)
        )

        XCTAssertEqual(result.outcome, .failure(.unknown))
        XCTAssertEqual(result.recordCount, 1)
    }

    func testRun_storageFailure_keepsAPICompletion() async throws {
        let session = makeSession(storage: RecordingBookmarkStorage(failsContainer: true))

        let result = try await run(stream([item(nil, .bookmark(link("a", parent: nil)))]), session: session)

        XCTAssertTrue(result.apiCompleted)
        XCTAssertEqual(result.outcome, .failure(.savingFailed))
    }

    func testRun_invalidRecord_skipsItAndSucceedsWithValidRecords() async throws {
        let result = try await run(stream([
            item(nil, .invalid),
            item(nil, .bookmark(link("a", parent: nil)))
        ]))

        XCTAssertTrue(result.apiCompleted)
        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 1)
    }

    func testRun_onlyInvalidRecords_fails() async throws {
        let result = try await run(stream([item(nil, .invalid)]))

        XCTAssertTrue(result.apiCompleted)
        XCTAssertEqual(result.outcome, .failure(.savingFailed))
        XCTAssertEqual(result.recordCount, 0)
    }

    func testRun_partialWriteFailure_succeedsWithSavedRecords() async throws {
        let session = makeSession(storage: RecordingBookmarkStorage(failingTitles: ["a"]))

        let result = try await run(stream([
            item(nil, .bookmark(link("a", parent: nil))),
            item(nil, .bookmark(link("b", parent: nil)))
        ]), session: session)

        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 1)
    }

    func testRun_bookmarksBeyondLimit_keepsEarlierOnesAndSucceeds() async throws {
        let session = makeSession(maximumBookmarkCount: 2)

        let result = try await run(stream((0..<3).map { item(nil, .bookmark(link("\($0)", parent: nil))) }), session: session)

        XCTAssertTrue(result.apiCompleted)
        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 2)
    }

    func testRun_withoutBookmarks_createsNoContainer() async throws {
        let storage = RecordingBookmarkStorage()

        _ = try await run(stream([item("Safari", .unsupported)]), session: makeSession(storage: storage))

        let calls = await storage.calls
        XCTAssertTrue(calls.isEmpty)
    }

    func testRun_historyVisits_areSavedAsSeparateVisitsAtTheirTimes() async throws {
        let bookmarkStorage = RecordingBookmarkStorage()
        let historyStorage = RecordingHistoryStorage()
        let url = try XCTUnwrap(URL(string: "https://example.com/"))
        let first = BrowserTransferHistoryVisit(url: url, title: "Example", millisecondsSince1970: 1_000)
        let second = BrowserTransferHistoryVisit(url: url, title: "Example", millisecondsSince1970: 2_000)

        let result = try await run(
            stream([item("Safari", .historyVisit(first)), item("Safari", .historyVisit(second))]),
            session: makeSession(storage: bookmarkStorage, historyStorage: historyStorage)
        )

        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 2)
        let visits = await historyStorage.visits
        XCTAssertEqual(visits, [first, second])
        let bookmarkCalls = await bookmarkStorage.calls
        XCTAssertTrue(bookmarkCalls.isEmpty)
    }

    func testRun_historyStorageFailure_skipsVisitAndSucceedsWithLaterVisits() async throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/"))
        let failing = BrowserTransferHistoryVisit(url: url, title: "Fails", millisecondsSince1970: 1_000)
        let saved = BrowserTransferHistoryVisit(url: url, title: "Saved", millisecondsSince1970: 2_000)
        let historyStorage = RecordingHistoryStorage(failingTitles: ["Fails"])

        let result = try await run(
            stream([item(nil, .historyVisit(failing)), item(nil, .historyVisit(saved))]),
            session: makeSession(historyStorage: historyStorage)
        )

        XCTAssertTrue(result.apiCompleted)
        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 1)
        let visits = await historyStorage.visits
        XCTAssertEqual(visits, [saved])
    }

    func testRun_allHistoryVisitsFail_fails() async throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/"))
        let visit = BrowserTransferHistoryVisit(url: url, title: "Fails", millisecondsSince1970: 1_000)

        let result = try await run(
            stream([item(nil, .historyVisit(visit))]),
            session: makeSession(historyStorage: RecordingHistoryStorage(failingTitles: ["Fails"]))
        )

        XCTAssertEqual(result.outcome, .failure(.savingFailed))
        XCTAssertEqual(result.recordCount, 0)
    }

    func testRun_readingListItems_countOnlyNewItemsAndSkipDuplicatesWithoutFailing() async throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/article"))
        let saved = BrowserTransferReadingListItem(url: url, title: "Article", lastVisitDate: nil)
        let duplicate = BrowserTransferReadingListItem(url: url, title: "Article again", lastVisitDate: nil)
        let storage = RecordingReadingListStorage()

        let result = try await run(
            stream([item(nil, .readingListItem(saved)), item(nil, .readingListItem(duplicate))]),
            session: makeSession(readingListStorage: storage)
        )

        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 1)
        let items = await storage.items
        XCTAssertEqual(items, [saved])
    }

    func testRun_readingListStorageFailure_withNothingSaved_failsImport() async throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/article"))
        let storage = RecordingReadingListStorage(fails: true)

        let result = try await run(
            stream([item(nil, .readingListItem(BrowserTransferReadingListItem(url: url, title: "A", lastVisitDate: nil)))]),
            session: makeSession(readingListStorage: storage)
        )

        XCTAssertTrue(result.apiCompleted)
        XCTAssertEqual(result.outcome, .failure(.savingFailed))
        XCTAssertEqual(result.recordCount, 0)
    }

    func testRun_readingListStorageFailure_withOtherRecordsSaved_succeeds() async throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/article"))

        let result = try await run(
            stream([
                item(nil, .readingListItem(BrowserTransferReadingListItem(url: url, title: "A", lastVisitDate: nil))),
                item(nil, .bookmark(link("a", parent: nil)))
            ]),
            session: makeSession(readingListStorage: RecordingReadingListStorage(fails: true))
        )

        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 1)
    }

    // MARK: - Helpers

    private func makeSession(
        storage: RecordingBookmarkStorage = RecordingBookmarkStorage(),
        historyStorage: RecordingHistoryStorage = RecordingHistoryStorage(),
        readingListStorage: RecordingReadingListStorage = RecordingReadingListStorage(),
        maximumBookmarkCount: Int = 100_000
    ) -> BrowserDataImportSession {
        return BrowserDataImportSession(
            bookmarkStorage: storage,
            historyStorage: historyStorage,
            readingListStorage: readingListStorage,
            maximumBookmarkCount: maximumBookmarkCount
        )
    }

    private func link(_ id: String, parent: String?) -> BrowserTransferBookmark {
        let url = URL(string: "https://example.com/\(id)")!
        return BrowserTransferBookmark(sourceIdentifier: id, parentIdentifier: parent, kind: .link(url), title: id)
    }

    private func item(_ name: String?, _ payload: BrowserDataImportItem.Payload) -> BrowserDataImportItem {
        return BrowserDataImportItem(sourceBrowserName: name, payload: payload)
    }

    private func stream(
        _ items: [BrowserDataImportItem],
        error: Error? = nil
    ) -> AsyncThrowingStream<BrowserDataImportItem, Error> {
        return AsyncThrowingStream { continuation in
            items.forEach { continuation.yield($0) }
            continuation.finish(throwing: error)
        }
    }

    private func run(
        _ records: AsyncThrowingStream<BrowserDataImportItem, Error>,
        session: BrowserDataImportSession? = nil
    ) async throws -> BrowserTransferResult {
        let result = await (session ?? makeSession()).run(records)
        return try XCTUnwrap(result)
    }
}

actor RecordingHistoryStorage: BrowserDataHistoryImportStorage {
    struct StorageError: Error {}

    private(set) var visits: [BrowserTransferHistoryVisit] = []
    private let failingTitles: Set<String>

    init(failingTitles: Set<String> = []) {
        self.failingTitles = failingTitles
    }

    func addVisit(_ visit: BrowserTransferHistoryVisit) async throws {
        if let title = visit.title, failingTitles.contains(title) { throw StorageError() }
        visits.append(visit)
    }
}

/// Keeps the first item per URL, like Firefox's reading list import.
actor RecordingReadingListStorage: BrowserDataReadingListImportStorage {
    struct StorageError: Error {}

    private(set) var items: [BrowserTransferReadingListItem] = []
    private let fails: Bool

    init(fails: Bool = false) {
        self.fails = fails
    }

    func addItem(_ item: BrowserTransferReadingListItem) async throws -> Bool {
        guard !fails else { throw StorageError() }
        guard !items.contains(where: { $0.url == item.url }) else { return false }
        items.append(item)
        return true
    }
}
