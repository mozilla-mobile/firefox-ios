// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import WebDataTransfer
import XCTest

@testable import Client

@MainActor
final class BrowserDataImportAlertTests: XCTestCase {
    private typealias Success = String.BrowserDataTransfer.ImportSuccess
    private typealias Failure = String.BrowserDataTransfer.ImportFailure

    func testSuccess_usesSourceNameAndDesignCopy() {
        let alert = BrowserDataImportAlert.make(for: result(.success, recordCount: 3, name: "Chrome"))

        XCTAssertEqual(alert.title, String(format: Success.Title, "Chrome"))
        XCTAssertEqual(alert.message, String(format: Success.Message, AppName.shortName.rawValue))
        XCTAssertEqual(alert.actions.map(\.title), [Success.GotItButton])
    }

    func testSuccess_withoutSavedData_usesSameMessage() {
        let alert = BrowserDataImportAlert.make(for: result(.success, recordCount: 0, name: "Chrome"))

        XCTAssertEqual(alert.message, String(format: Success.Message, AppName.shortName.rawValue))
    }

    func testSuccess_withoutSourceName_usesFallbackName() {
        let alert = BrowserDataImportAlert.make(for: result(.success, recordCount: 1, name: nil))

        XCTAssertEqual(alert.title, String(format: Success.Title, "Browser"))
    }

    func testFailure_everyReason_usesGenericCopyWithSourceName() {
        let reasons: [BrowserTransferResult.FailureReason] = [
            .savingFailed, .invalidRequest, .interrupted, .readingFailed, .unknown
        ]

        for reason in reasons {
            let alert = BrowserDataImportAlert.make(for: result(.failure(reason), recordCount: 5, name: "Chrome"))

            XCTAssertEqual(alert.title, String(format: Failure.Title, "Chrome"))
            XCTAssertEqual(alert.message, Failure.Message)
            XCTAssertEqual(alert.actions.map(\.title), [Failure.DismissButton])
        }
    }

    func testFailure_withoutSourceName_usesFallbackName() {
        let alert = BrowserDataImportAlert.makeFailure()

        XCTAssertEqual(alert.title, String(format: Failure.Title, "Browser"))
    }

    private func result(
        _ outcome: BrowserTransferResult.Outcome,
        recordCount: Int,
        name: String?
    ) -> BrowserTransferResult {
        return BrowserTransferResult(apiCompleted: true, outcome: outcome, recordCount: recordCount, sourceBrowserName: name)
    }
}
