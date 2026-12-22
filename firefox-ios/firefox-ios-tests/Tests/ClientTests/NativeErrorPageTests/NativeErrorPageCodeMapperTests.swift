// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

final class NativeErrorPageCodeMapperTests: XCTestCase {
    private let originalURL = URL(string: "https://example.com")!

    func testCertBadDomain_returnsBadCertDomain() throws {
        XCTAssertEqual(try name(type: .certBadDomain), "SSL_ERROR_BAD_CERT_DOMAIN")
    }

    func testCertUnknownIssuer_returnsUnknownIssuer() throws {
        XCTAssertEqual(try name(type: .certUnknownIssuer), "SEC_ERROR_UNKNOWN_ISSUER")
    }

    func testCertExpired_returnsExpiredCertificate() throws {
        XCTAssertEqual(try name(type: .certExpired), "SEC_ERROR_EXPIRED_CERTIFICATE")
    }

    func testCertNotYetValid_returnsNotYetValidCertificate() throws {
        XCTAssertEqual(try name(type: .certNotYetValid), "MOZILLA_PKIX_ERROR_NOT_YET_VALID_CERTIFICATE")
    }

    func testNoInternet_returnsOffline() throws {
        XCTAssertEqual(try name(type: .noInternet, errorCode: NSURLErrorNotConnectedToInternet), "NS_ERROR_OFFLINE")
    }

    func testVPN_returnsConnectionRefused() throws {
        XCTAssertEqual(try name(type: .vpn, errorCode: NSURLErrorCannotConnectToHost), "NS_ERROR_CONNECTION_REFUSED")
    }

    func testNoResponse_zeroByteResource_returnsNetReset() throws {
        XCTAssertEqual(try name(type: .noResponse, errorCode: NSURLErrorZeroByteResource), "NS_ERROR_NET_RESET")
    }

    func testNoResponse_badServerResponse_returnsCorruptedContent() throws {
        XCTAssertEqual(try name(type: .noResponse, errorCode: NSURLErrorBadServerResponse), "NS_ERROR_CORRUPTED_CONTENT")
    }

    func testNoResponse_connectionLost_returnsNetInterrupt() throws {
        XCTAssertEqual(try name(type: .noResponse, errorCode: NSURLErrorNetworkConnectionLost), "NS_ERROR_NET_INTERRUPT")
    }

    func testGeneric_secureConnectionFailed_returnsAppleCode() throws {
        XCTAssertEqual(try name(type: .generic, errorCode: NSURLErrorSecureConnectionFailed), "-1200")
    }

    func testBadCert_returnsAppleCode() throws {
        XCTAssertEqual(try name(type: .badCert, errorCode: NSURLErrorServerCertificateUntrusted), "-1202")
    }

    // MARK: - Helpers

    private func name(type: NativeErrorPageType, errorCode: Int = -1) throws -> String {
        let errorPage = try XCTUnwrap(NativeErrorPageURL(type: type, originalURL: originalURL, errorCode: errorCode))
        return NativeErrorPageCodeMapper.name(for: errorPage)
    }
}
