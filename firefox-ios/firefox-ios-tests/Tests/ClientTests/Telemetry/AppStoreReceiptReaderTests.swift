// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

@MainActor
final class AppStoreReceiptReaderTests: XCTestCase {
    func testOriginalAppVersion_withoutReceiptURL_returnsNil() async throws {
        let reader = AppStoreReceiptReader(receiptURL: nil)

        let version = try await reader.originalAppVersion()

        XCTAssertFalse(reader.receiptExists)
        XCTAssertNil(version)
    }

    func testOriginalAppVersion_withMissingFile_returnsNil() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let reader = AppStoreReceiptReader(receiptURL: url)

        let version = try await reader.originalAppVersion()

        XCTAssertFalse(reader.receiptExists)
        XCTAssertNil(version)
    }

    func testOriginalAppVersion_withReceipt_readsOriginalBuildFromFile() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let data = try XCTUnwrap(Data(base64Encoded: AppStoreReceiptParserTests.receiptWithBothBuilds))
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let reader = AppStoreReceiptReader(receiptURL: url)

        let version = try await reader.originalAppVersion()

        XCTAssertTrue(reader.receiptExists)
        XCTAssertEqual(version, "12345")
    }
}
