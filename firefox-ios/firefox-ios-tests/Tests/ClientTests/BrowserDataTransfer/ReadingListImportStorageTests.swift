// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import Storage
import WebDataTransfer
import XCTest

@testable import Client

final class ReadingListImportStorageTests: XCTestCase {
    func testAddItem_newURL_isSavedUnreadWithDeviceName() async throws {
        let readingList = makeProfile().readingList
        let storage = ReadingListImportStorage(readingList: readingList, deviceName: "Test Device")
        let url = try XCTUnwrap(URL(string: "https://example.com/new"))

        let added = try await storage.addItem(BrowserTransferReadingListItem(url: url, title: "New", lastVisitDate: nil))

        XCTAssertTrue(added)
        let saved = try XCTUnwrap(readingList.getRecordWithURL(url.absoluteString).value.successValue)
        XCTAssertEqual(saved.title, "New")
        XCTAssertEqual(saved.addedBy, "Test Device")
        XCTAssertTrue(saved.unread)
    }

    func testAddItem_savedURL_keepsReadingStateAndTitle() async throws {
        let readingList = makeProfile().readingList
        let url = "https://example.com/saved"
        let created = readingList.createRecordWithURL(url, title: "Saved", addedBy: "Phone")
        let original = try XCTUnwrap(created.value.successValue)
        let read = try XCTUnwrap(readingList.updateRecord(original, unread: false).value.successValue)
        let storage = ReadingListImportStorage(readingList: readingList, deviceName: "Test Device")

        let added = try await storage.addItem(
            BrowserTransferReadingListItem(url: try XCTUnwrap(URL(string: url)), title: "Imported", lastVisitDate: Date())
        )

        XCTAssertFalse(added)
        let saved = try XCTUnwrap(readingList.getRecordWithURL(url).value.successValue)
        XCTAssertEqual(saved, read)
        XCTAssertFalse(saved.unread)
    }
}
