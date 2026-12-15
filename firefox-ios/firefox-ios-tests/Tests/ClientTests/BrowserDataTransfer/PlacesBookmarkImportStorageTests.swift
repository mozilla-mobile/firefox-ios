// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import MozillaAppServices
import Shared
import Storage
import XCTest

@testable import Client

final class PlacesBookmarkImportStorageTests: XCTestCase {
    func testFolderTitle_includesDate() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let year = String(Calendar.current.component(.year, from: date))

        let title = PlacesBookmarkImportStorage.folderTitle(date: date)

        XCTAssertTrue(title.contains(year))
        XCTAssertFalse(title.contains("%"))
    }

    func testCreate_writesContainerInMobileRootWithNestedItems() async throws {
        let places = makeProfile().places
        let storage = PlacesBookmarkImportStorage(places: places, importDate: Date(timeIntervalSince1970: 0))

        let containerID = try await storage.createImportFolder()
        let folderID = try await storage.createFolder(title: "Work", parentID: containerID)
        try await storage.createBookmark(url: URL(string: "https://example.com/")!, title: "Example", parentID: folderID)
        let secondContainerID = try await storage.createImportFolder()

        let mobile = try XCTUnwrap(places.getBookmarksTree(rootGUID: BookmarkRoots.MobileFolderGUID, recursive: true)
            .value.successValue as? BookmarkFolderData)
        let containers = mobile.children?.compactMap { $0 as? BookmarkFolderData } ?? []
        XCTAssertEqual(containers.map(\.guid), [containerID, secondContainerID])
        XCTAssertNotEqual(containerID, secondContainerID)

        let work = try XCTUnwrap(containers.first?.children?.first as? BookmarkFolderData)
        XCTAssertEqual(work.title, "Work")
        let bookmark = try XCTUnwrap(work.children?.first as? BookmarkItemData)
        XCTAssertEqual(bookmark.url, "https://example.com/")
        XCTAssertEqual(bookmark.title, "Example")
    }
}
