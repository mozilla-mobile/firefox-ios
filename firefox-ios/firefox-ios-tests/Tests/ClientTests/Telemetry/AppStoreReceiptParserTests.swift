// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

final class AppStoreReceiptParserTests: XCTestCase {
    private let parser = AppStoreReceiptParser()

    func testOriginalAppVersion_withBothBuilds_returnsOriginalBuild() throws {
        let data = try XCTUnwrap(Data(base64Encoded: Self.receiptWithBothBuilds))

        XCTAssertEqual(parser.originalAppVersion(in: data), "12345")
    }

    func testOriginalAppVersion_withOnlyCurrentBuild_returnsNil() throws {
        let data = try XCTUnwrap(Data(base64Encoded: Self.receiptWithCurrentBuildOnly))

        XCTAssertNil(parser.originalAppVersion(in: data))
    }

    func testOriginalAppVersion_withInvalidType_returnsNil() throws {
        let data = try XCTUnwrap(Data(base64Encoded: Self.receiptWithInvalidVersionType))

        XCTAssertNil(parser.originalAppVersion(in: data))
    }

    func testOriginalAppVersion_withTruncatedReceipt_returnsNil() {
        XCTAssertNil(parser.originalAppVersion(in: Data([0x30, 0x01])))
    }

    // Synthetic signed-data container with build 98765 in field 3 and 12345 in field 19.
    static let receiptWithBothBuilds =
        "MEsGCSqGSIb3DQEHAqA+MDwCAQExADAzBgkqhkiG9w0BBwGgJgQkMSIwDwIBAwIBAQQHDAU5ODc2NTAPAgETAgEBBAcMBTEyMzQ1MQA="

    private static let receiptWithCurrentBuildOnly =
        "MDoGCSqGSIb3DQEHAqAtMCsCAQExADAiBgkqhkiG9w0BBwGgFQQTMREwDwIBAwIBAQQHDAU5ODc2NTEA"

    private static let receiptWithInvalidVersionType =
        "MEcGCSqGSIb3DQEHAqA6MDgCAQExADAvBgkqhkiG9w0BBwGgIgQgMR4wDwIBAwIBAQQHDAU5ODc2NTALAgETAgEBBAMCATExAA=="
}
