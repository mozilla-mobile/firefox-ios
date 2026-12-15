// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import BrowserKit
import XCTest
@testable import WebDataTransfer

final class BrowserDataImporterMappingTests: XCTestCase {
    func testItem_bookmarkLink_mapsFieldsAndTreatsEmptyParentAsTopLevel() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let url = try XCTUnwrap(URL(string: "https://example.com"))
        let record = BEBrowserDataBookmark(
            isFolder: false, title: "Example", identifier: "1", url: url, parentIdentifier: ""
        )

        guard case .bookmark(let bookmark) = BrowserDataImporter.item(for: record).payload else {
            return XCTFail("Expected a bookmark")
        }

        XCTAssertEqual(
            bookmark,
            BrowserTransferBookmark(sourceIdentifier: "1", parentIdentifier: nil, kind: .link(url), title: "Example")
        )
    }

    func testItem_bookmarkLinkWithoutURL_isInvalid() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let record = BEBrowserDataBookmark(
            isFolder: false, title: "Broken", identifier: "1", url: nil, parentIdentifier: nil
        )

        guard case .invalid = BrowserDataImporter.item(for: record).payload else { return XCTFail("Expected invalid") }
    }

    func testItem_plainRecord_isUnsupportedAndKeepsSourceName() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let record = BEBrowserData(
            sourceApplicationBundleIdentifier: "com.apple.mobilesafari",
            sourceApplicationLocalizedName: "Safari"
        )

        let item = BrowserDataImporter.item(for: record)

        guard case .unsupported = item.payload else { return XCTFail("Expected unsupported") }
        XCTAssertEqual(item.sourceBrowserName, "Safari")
    }

    func testItem_historyVisit_keepsOneVisitAtItsDate() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let url = try XCTUnwrap(URL(string: "https://example.com/page"))
        let date = Date(timeIntervalSince1970: 1_700_000_000.25)
        let record = BEBrowserDataHistoryVisit(
            url: url,
            dateOfLastVisit: date,
            title: "Page",
            loadedSuccessfully: true,
            httpGet: true,
            redirectSourceURL: nil,
            redirectSourceDateOfVisit: nil,
            redirectDestinationURL: nil,
            redirectDestinationDateOfVisit: nil,
            visitCount: 12
        )

        guard case .historyVisit(let visit) = BrowserDataImporter.item(for: record).payload else {
            return XCTFail("Expected a history visit")
        }

        XCTAssertEqual(visit, BrowserTransferHistoryVisit(url: url, title: "Page", visitDate: date))
    }

    func testItem_readingListItem_keepsOptionalLastVisitDate() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let url = try XCTUnwrap(URL(string: "https://example.com/article"))
        let date = Date(timeIntervalSince1970: 1_700_000_000)

        let visitedRecord = BEBrowserDataReadingListItem(title: "A", url: url, dateOfLastVisit: date)
        let unvisitedRecord = BEBrowserDataReadingListItem(title: "B", url: url, dateOfLastVisit: nil)
        let visited = BrowserDataImporter.item(for: visitedRecord)
        let unvisited = BrowserDataImporter.item(for: unvisitedRecord)

        guard case .readingListItem(let visitedItem) = visited.payload,
              case .readingListItem(let unvisitedItem) = unvisited.payload else {
            return XCTFail("Expected reading list items")
        }
        XCTAssertEqual(visitedItem, BrowserTransferReadingListItem(url: url, title: "A", lastVisitDate: date))
        XCTAssertNil(unvisitedItem.lastVisitDate)
    }

    func testItem_extension_isSkipped() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let record = BEBrowserDataExtension(
            displayName: "Blocker", developerName: "Dev", identifier: "x", storeIdentifier: "1"
        )

        guard case .unsupported = BrowserDataImporter.item(for: record).payload else {
            return XCTFail("Expected unsupported")
        }
    }

    @MainActor
    func testToken_validUUID_isReturned() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let token = UUID()

        let result = BrowserDataImporter.token(from: [BEBrowserDataImportManager.importTokenUserInfoKey: token])

        XCTAssertEqual(result, token)
    }

    @MainActor
    func testToken_missingOrWrongType_isNil() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let key = BEBrowserDataImportManager.importTokenUserInfoKey

        XCTAssertNil(BrowserDataImporter.token(from: nil))
        XCTAssertNil(BrowserDataImporter.token(from: [:]))
        XCTAssertNil(BrowserDataImporter.token(from: [key: UUID().uuidString]))
    }

    @MainActor
    func testImportData_recordStream_completesWithSourceName() async throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let records = AsyncThrowingStream<BEBrowserData, Error> { continuation in
            continuation.yield(BEBrowserData(
                sourceApplicationBundleIdentifier: "com.apple.mobilesafari",
                sourceApplicationLocalizedName: "Safari"
            ))
            continuation.yield(BEBrowserDataBookmark(
                isFolder: false,
                title: "Example",
                identifier: "1",
                url: URL(string: "https://example.com"),
                parentIdentifier: nil
            ))
            continuation.yield(BEBrowserDataExtension(
                displayName: "Blocker", developerName: "Dev", identifier: "x", storeIdentifier: "1"
            ))
            continuation.finish()
        }

        let imported = await BrowserDataImporter.importData(
            from: records,
            bookmarkStorage: RecordingBookmarkStorage(),
            historyStorage: RecordingHistoryStorage(),
            readingListStorage: RecordingReadingListStorage()
        )
        let result = try XCTUnwrap(imported)

        XCTAssertTrue(result.apiCompleted)
        XCTAssertEqual(result.outcome, .success)
        XCTAssertEqual(result.recordCount, 1)
        XCTAssertEqual(result.sourceBrowserName, "Safari")
    }
}
