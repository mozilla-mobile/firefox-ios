// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import MozillaAppServices
import Storage
import WebDataTransfer
import XCTest

@testable import Client

/// Transfers span the handoff between browsers, so the app can close Places in the background while one is running.
final class BrowserDataTransferClosedPlacesTests: XCTestCase {
    func testImportStorages_reopenPlacesClosedInTheBackground() async throws {
        let places = makeProfile().places
        _ = places.forceClose()
        let url = try XCTUnwrap(URL(string: "https://example.com/"))

        let folder = try await PlacesBookmarkImportStorage(places: places).createImportFolder()
        _ = places.forceClose()
        try await PlacesHistoryImportStorage(places: places).addVisit(
            BrowserTransferHistoryVisit(url: url, title: "Example", millisecondsSince1970: 1_600_000_000_000)
        )

        XCTAssertFalse(folder.isEmpty)
        XCTAssertTrue(places.isOpen)
    }
}
