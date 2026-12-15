// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import WebDataTransfer

final class BrowserDataBookmarkImporterTests: XCTestCase {
    func testCreationOrder_childrenBeforeParents_areReorderedWithSiblingOrderKept() {
        let order = BrowserDataBookmarkImporter.creationOrder([
            link("a", parent: "work"),
            link("b", parent: "nested"),
            folder("nested", parent: "work"),
            link("c", parent: "work"),
            folder("work", parent: nil)
        ])

        XCTAssertEqual(order.map(\.bookmark.sourceIdentifier), ["work", "a", "nested", "b", "c"])
        XCTAssertEqual(order.map(\.parentSourceID), [nil, "work", "work", "nested", "work"])
    }

    func testCreationOrder_missingSelfAndLinkParents_moveToContainer() {
        let order = BrowserDataBookmarkImporter.creationOrder([
            link("orphan", parent: "gone"),
            folder("self", parent: "self"),
            link("page", parent: nil),
            link("underLink", parent: "page")
        ])

        XCTAssertEqual(order.map(\.bookmark.sourceIdentifier), ["orphan", "self", "page", "underLink"])
        XCTAssertEqual(order.map(\.parentSourceID), [nil, nil, nil, nil])
    }

    func testCreationOrder_cycle_isBrokenOnceAndKeepsEveryItem() {
        let order = BrowserDataBookmarkImporter.creationOrder([
            folder("x", parent: "y"),
            folder("y", parent: "x"),
            link("inY", parent: "y")
        ])

        XCTAssertEqual(order.map(\.bookmark.sourceIdentifier), ["y", "x", "inY"])
        XCTAssertEqual(order.map(\.parentSourceID), [nil, "y", "y"])
    }

    func testCreationOrder_childOfCycleReceivedFirst_keepsItsParent() {
        let order = BrowserDataBookmarkImporter.creationOrder([
            link("c", parent: "a"),
            folder("a", parent: "b"),
            folder("b", parent: "a")
        ])

        XCTAssertEqual(order.map(\.bookmark.sourceIdentifier), ["b", "a", "c"])
        XCTAssertEqual(order.map(\.parentSourceID), [nil, "b", "a"])
    }

    func testCreationOrder_duplicateIdentifiers_keepFirstItem() {
        let order = BrowserDataBookmarkImporter.creationOrder([
            folder("dup", parent: nil),
            link("dup", parent: nil)
        ])

        XCTAssertEqual(order.count, 1)
        XCTAssertEqual(order.first?.bookmark.kind, .folder)
    }

    func testCreationOrder_deepHierarchy_doesNotRecurse() {
        let depth = 20_000
        let bookmarks = (0..<depth).map { folder("\($0)", parent: $0 == 0 ? nil : "\($0 - 1)") }.reversed()

        let order = BrowserDataBookmarkImporter.creationOrder(Array(bookmarks))

        XCTAssertEqual(order.count, depth)
        XCTAssertEqual(order.first?.bookmark.sourceIdentifier, "0")
        XCTAssertEqual(order.last?.parentSourceID, "\(depth - 2)")
    }

    func testSave_createsFreshContainerAndPreservesNestedNames() async {
        let storage = RecordingBookmarkStorage()
        let importer = BrowserDataBookmarkImporter(storage: storage)

        let outcome = await importer.save([
            link("a", parent: "work", title: "Docs"),
            folder("work", parent: nil, title: "Work")
        ])

        XCTAssertEqual(outcome, .init(savedCount: 2, failed: false))
        let calls = await storage.calls
        XCTAssertEqual(calls, [
            .container(id: "id1"),
            .folder(title: "Work", parentID: "id1", id: "id2"),
            .bookmark(url: "https://example.com/a", title: "Docs", parentID: "id2")
        ])
    }

    func testSave_independentImports_useSeparateContainers() async {
        let storage = RecordingBookmarkStorage()
        let importer = BrowserDataBookmarkImporter(storage: storage)

        _ = await importer.save([link("a", parent: nil)])
        _ = await importer.save([link("a", parent: nil)])

        let containers = await storage.calls.filter {
            if case .container = $0 { return true }
            return false
        }
        XCTAssertEqual(containers, [
            .container(id: "id1"),
            .container(id: "id3")
        ])
    }

    func testSave_noBookmarks_createsNoContainer() async {
        let storage = RecordingBookmarkStorage()

        let outcome = await BrowserDataBookmarkImporter(storage: storage).save([])

        XCTAssertEqual(outcome, .init(savedCount: 0, failed: false))
        let calls = await storage.calls
        XCTAssertTrue(calls.isEmpty)
    }

    func testSave_failedFolder_skipsItsContentsAndKeepsOtherItems() async {
        let storage = RecordingBookmarkStorage(failingTitles: ["Broken"])

        let outcome = await BrowserDataBookmarkImporter(storage: storage).save([
            folder("broken", parent: nil, title: "Broken"),
            link("inside", parent: "broken"),
            link("outside", parent: nil)
        ])

        XCTAssertEqual(outcome, .init(savedCount: 1, failed: true))
        let calls = await storage.calls
        XCTAssertEqual(calls.last, .bookmark(url: "https://example.com/outside", title: "outside", parentID: "id1"))
        XCTAssertEqual(calls.count, 2)
    }

    func testSave_containerFailure_failsWithoutSaving() async {
        let storage = RecordingBookmarkStorage(failsContainer: true)

        let outcome = await BrowserDataBookmarkImporter(storage: storage)
            .save([link("a", parent: nil)])

        XCTAssertEqual(outcome, .init(savedCount: 0, failed: true))
    }

    // MARK: - Helpers

    private func folder(_ id: String, parent: String?, title: String? = nil) -> BrowserTransferBookmark {
        return BrowserTransferBookmark(sourceIdentifier: id, parentIdentifier: parent, kind: .folder, title: title ?? id)
    }

    private func link(_ id: String, parent: String?, title: String? = nil) -> BrowserTransferBookmark {
        let url = URL(string: "https://example.com/\(id)")!
        return BrowserTransferBookmark(sourceIdentifier: id, parentIdentifier: parent, kind: .link(url), title: title ?? id)
    }
}

actor RecordingBookmarkStorage: BrowserDataBookmarkImportStorage {
    enum Call: Equatable {
        case container(id: String)
        case folder(title: String, parentID: String, id: String)
        case bookmark(url: String, title: String, parentID: String)
    }

    struct StorageError: Error {}

    private(set) var calls: [Call] = []
    private let failingTitles: Set<String>
    private let failsContainer: Bool
    private var nextID = 0

    init(failingTitles: Set<String> = [], failsContainer: Bool = false) {
        self.failingTitles = failingTitles
        self.failsContainer = failsContainer
    }

    func createImportFolder() async throws -> String {
        guard !failsContainer else { throw StorageError() }
        let id = makeID()
        calls.append(.container(id: id))
        return id
    }

    func createFolder(title: String, parentID: String) async throws -> String {
        guard !failingTitles.contains(title) else { throw StorageError() }
        let id = makeID()
        calls.append(.folder(title: title, parentID: parentID, id: id))
        return id
    }

    func createBookmark(url: URL, title: String, parentID: String) async throws {
        guard !failingTitles.contains(title) else { throw StorageError() }
        _ = makeID()
        calls.append(.bookmark(url: url.absoluteString, title: title, parentID: parentID))
    }

    private func makeID() -> String {
        nextID += 1
        return "id\(nextID)"
    }
}
