// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean
import XCTest

@testable import Client

final class BrowserDataImportTelemetryTests: XCTestCase {
    func testImportSucceeded_recordsSuccessEventWithoutExtras() throws {
        let gleanWrapper = MockGleanWrapper()

        BrowserDataImportTelemetry(gleanWrapper: gleanWrapper).importSucceeded()

        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)
        XCTAssert(savedMetric === GleanMetrics.BrowserDataTransfer.importSuccessful)
        XCTAssertEqual(gleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 0)
    }
}
