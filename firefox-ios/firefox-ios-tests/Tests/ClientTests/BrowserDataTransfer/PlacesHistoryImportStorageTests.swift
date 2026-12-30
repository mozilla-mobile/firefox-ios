// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import MozillaAppServices
import Storage
import WebDataTransfer
import XCTest

@testable import Client

final class PlacesHistoryImportStorageTests: XCTestCase {
    func testAddVisit_repeatedURL_keepsEachVisitWithMillisecondTimestamps() async throws {
        let places = makeProfile().places
        let storage = PlacesHistoryImportStorage(places: places)
        let url = try XCTUnwrap(URL(string: "https://example.com/page"))
        let older = BrowserTransferHistoryVisit(url: url, title: "Page", millisecondsSince1970: 1_600_000_000_000)
        let newer = BrowserTransferHistoryVisit(url: url, title: "Page", millisecondsSince1970: 1_600_000_060_500)

        try await storage.addVisit(older)
        try await storage.addVisit(newer)

        let page = try XCTUnwrap(places.getVisitPageWithBound(limit: 10, offset: 0, excludedTypes: VisitTransitionSet(0))
            .value.successValue)
        XCTAssertEqual(page.infos.map(\.timestamp).sorted(), [1_600_000_000_000, 1_600_000_060_500])
        XCTAssertEqual(Set(page.infos.map(\.url)), ["https://example.com/page"])
        XCTAssertEqual(page.infos.first?.title, "Page")
    }
}
