// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Shared
@testable import Storage
import XCTest

final class HistoryFrecencyPerfTests: XCTestCase {
    func testFrecencyPerf() throws {
        let files = makeTemporaryFiles()
        let places = RustPlaces(databasePath: files.pathEnsuringRoot(for: "places.db"))
        places.reopenIfClosed()
        let count = 100

        _ = places.deleteEverythingHistory().value

        populateHistoryForFrecencyCalculations(places, siteCount: count)
        self.measureMetrics([XCTPerformanceMetric.wallClockTime], automaticallyStartMeasuring: true) {
            _ = places.queryAutocomplete(matchingSearchQuery: "", limit: 10).value
            self.stopMeasuring()
        }
    }
}
