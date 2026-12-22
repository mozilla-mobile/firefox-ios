// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// Firefox history storage used by imports.
public protocol BrowserDataHistoryImportStorage: Sendable {
    /// Records one visit at its original time.
    func addVisit(_ visit: BrowserTransferHistoryVisit) async throws
}

/// Firefox reading list storage used by imports.
public protocol BrowserDataReadingListImportStorage: Sendable {
    /// Adds the item unless its URL is already saved, keeping the saved item's reading state.
    /// Returns `false` when the URL was already present.
    func addItem(_ item: BrowserTransferReadingListItem) async throws -> Bool
}

/// One incoming import record, already translated from BrowserKit.
struct BrowserDataImportItem: Sendable {
    enum Payload: Sendable {
        /// Data Firefox does not import, such as extensions.
        case unsupported
        /// A supported record that could not be mapped, such as a bookmark link without a URL.
        case invalid
        case bookmark(BrowserTransferBookmark)
        case historyVisit(BrowserTransferHistoryVisit)
        case readingListItem(BrowserTransferReadingListItem)
    }

    let sourceBrowserName: String?
    let payload: Payload
}

/// Processes one import stream and reports the API outcome separately from Firefox's own processing.
///
/// Records Firefox cannot save, such as invalid records, records over the limit, or failed writes, are skipped.
/// The import still succeeds when at least one record was saved, and fails with `savingFailed` only when none was.
struct BrowserDataImportSession {
    private let bookmarkStorage: BrowserDataBookmarkImportStorage
    private let historyStorage: BrowserDataHistoryImportStorage
    private let readingListStorage: BrowserDataReadingListImportStorage
    /// Bookmarks are kept in memory until the stream ends so their hierarchy can be resolved.
    private let maximumBookmarkCount: Int

    init(
        bookmarkStorage: BrowserDataBookmarkImportStorage,
        historyStorage: BrowserDataHistoryImportStorage,
        readingListStorage: BrowserDataReadingListImportStorage,
        maximumBookmarkCount: Int = 100_000
    ) {
        self.bookmarkStorage = bookmarkStorage
        self.historyStorage = historyStorage
        self.readingListStorage = readingListStorage
        self.maximumBookmarkCount = maximumBookmarkCount
    }

    /// Returns `nil` when the import was cancelled, which ends the flow without a result. Data received
    /// before a cancellation or error is still saved.
    func run<Records: AsyncSequence>(_ records: Records) async -> BrowserTransferResult?
    where Records.Element == BrowserDataImportItem {
        var sourceName: String?
        var hasConflictingSourceNames = false
        var failure: BrowserTransferResult.FailureReason?
        var hasSkippedRecords = false
        var apiCompleted = false
        var cancelled = false
        var bookmarks: [BrowserTransferBookmark] = []
        var savedVisitCount = 0
        var savedReadingListCount = 0

        do {
            for try await item in records {
                if let name = item.sourceBrowserName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                    if sourceName == nil {
                        sourceName = name
                    } else if name != sourceName {
                        hasConflictingSourceNames = true
                    }
                }

                switch item.payload {
                case .unsupported:
                    continue
                case .invalid:
                    hasSkippedRecords = true
                case .bookmark(let bookmark):
                    guard bookmarks.count < maximumBookmarkCount else {
                        hasSkippedRecords = true
                        continue
                    }
                    bookmarks.append(bookmark)
                case .historyVisit(let visit):
                    do {
                        try await historyStorage.addVisit(visit)
                        savedVisitCount += 1
                    } catch {
                        hasSkippedRecords = true
                    }
                case .readingListItem(let readingListItem):
                    do {
                        if try await readingListStorage.addItem(readingListItem) {
                            savedReadingListCount += 1
                        }
                    } catch {
                        hasSkippedRecords = true
                    }
                }
            }
            if Task.isCancelled {
                cancelled = true
            } else {
                apiCompleted = true
            }
        } catch {
            if let reason = BrowserDataTransferErrors.failureReason(for: error) {
                failure = failure ?? reason
            } else {
                cancelled = true
            }
        }

        let bookmarkOutcome = await BrowserDataBookmarkImporter(storage: bookmarkStorage)
            .save(bookmarks)
        let savedCount = bookmarkOutcome.savedCount + savedVisitCount + savedReadingListCount
        if (hasSkippedRecords || bookmarkOutcome.failed) && savedCount == 0 {
            failure = failure ?? .savingFailed
        }
        guard !cancelled else { return nil }

        return BrowserTransferResult(
            apiCompleted: apiCompleted,
            outcome: failure.map { .failure($0) } ?? .success,
            recordCount: savedCount,
            sourceBrowserName: hasConflictingSourceNames ? nil : sourceName
        )
    }
}
