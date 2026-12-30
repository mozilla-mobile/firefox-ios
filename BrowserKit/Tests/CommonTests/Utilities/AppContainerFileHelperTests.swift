// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import Common

final class AppContainerFileHelperTests: XCTestCase {
    private let oldContainer = "/private/var/mobile/Containers/Data/Application/A791528C-2346-4501-AD30-AA452654C921"
    private let currentContainer = "/var/mobile/Containers/Data/Application/0D5E1F4B-7C2A-4E1B-9C77-3B6F2E8A1D44"

    func testRelocatedURL_fileInOldContainer_returnsSameFileInCurrentContainer() throws {
        let url = try XCTUnwrap(URL(string: "file://\(oldContainer)/Documents/Downloads/index.htm#INDEX"))

        let relocated = relocatedURL(for: url)

        XCTAssertEqual(relocated?.absoluteString, "file://\(currentContainer)/Documents/Downloads/index.htm#INDEX")
    }

    func testRelocatedURL_keepsQueryAndEncodedFileName() throws {
        let url = try XCTUnwrap(URL(string: "file://\(oldContainer)/Documents/Downloads/My%20Notes.html?page=2"))

        let relocated = relocatedURL(for: url)

        XCTAssertEqual(relocated?.absoluteString, "file://\(currentContainer)/Documents/Downloads/My%20Notes.html?page=2")
        XCTAssertEqual(relocated?.lastPathComponent, "My Notes.html")
    }

    func testRelocatedURL_fileAlreadyInCurrentContainer_returnsNil() throws {
        let url = try XCTUnwrap(URL(string: "file://\(currentContainer)/Documents/Downloads/index.htm"))

        XCTAssertNil(relocatedURL(for: url))
    }

    func testRelocatedURL_webPage_returnsNil() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/Containers/Data/Application/1234/index.htm"))

        XCTAssertNil(relocatedURL(for: url))
    }

    func testRelocatedURL_fileOutsideAppContainer_returnsNil() throws {
        let url = try XCTUnwrap(URL(string: "file:///tmp/index.htm"))

        XCTAssertNil(relocatedURL(for: url))
    }

    func testRelocatedURL_homeDirectoryIsNotAnAppContainer_returnsNil() throws {
        let url = try XCTUnwrap(URL(string: "file://\(oldContainer)/Documents/Downloads/index.htm"))

        XCTAssertNil(AppContainerFileHelper.relocatedURL(for: url,
                                                         inAppContainer: URL(fileURLWithPath: "/Users/someone")))
    }

    // MARK: - Helper

    private func relocatedURL(for url: URL) -> URL? {
        return AppContainerFileHelper.relocatedURL(for: url, inAppContainer: URL(fileURLWithPath: currentContainer))
    }
}
