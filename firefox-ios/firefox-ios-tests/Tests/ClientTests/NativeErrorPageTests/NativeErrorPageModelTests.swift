// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Shared

@testable import Client

final class NativeErrorPageModelTests: XCTestCase {
    private let originalURL = URL(string: "https://example.com")!

    func testNoInternet_showsNoInternetPage() throws {
        let subject = try createSubject(type: .noInternet)

        XCTAssertEqual(subject.title, .NativeErrorPage.NoInternet.TitleLabel)
        XCTAssertEqual(subject.primaryButton, .tryAgain)
        XCTAssertNil(subject.advanced)
    }

    func testNoResponse_showsNoResponsePage() throws {
        let subject = try createSubject(type: .noResponse)

        XCTAssertEqual(subject.title, .NativeErrorPage.NoResponse.TitleLabel)
        XCTAssertTrue(subject.description.contains("example.com"))
        XCTAssertEqual(subject.primaryButton, .tryAgain)
        XCTAssertNil(subject.advanced)
    }

    func testVPN_showsVPNPage() throws {
        let subject = try createSubject(type: .vpn)

        XCTAssertEqual(subject.title, .VPN.ErrorPage.Title)
        XCTAssertEqual(subject.primaryButton, .tryAgain)
        XCTAssertNil(subject.advanced)
    }

    func testGeneric_showsGenericPage() throws {
        let subject = try createSubject(type: .generic)

        XCTAssertEqual(subject.title, .NativeErrorPage.Generic.TitleLabel)
        XCTAssertTrue(subject.description.contains("example.com"))
        XCTAssertEqual(subject.primaryButton, .tryAgain)
        XCTAssertNil(subject.advanced)
    }

    func testWayback_showsGenericPage() throws {
        let subject = try createSubject(type: .wayback)

        XCTAssertEqual(subject.title, .NativeErrorPage.Generic.TitleLabel)
        XCTAssertNil(subject.advanced)
    }

    func testBadCert_showsBadCertPage() throws {
        let subject = try createSubject(type: .badCert)

        XCTAssertEqual(subject.title, .NativeErrorPage.Security.TitleLabel)
        XCTAssertEqual(subject.description, .NativeErrorPage.Security.BadCert.Description)
        XCTAssertEqual(subject.primaryButton, .goBack)
        XCTAssertNotNil(subject.advanced)
    }

    func testCertBadDomain_showsBadDomainPage() throws {
        let subject = try createSubject(type: .certBadDomain)

        XCTAssertEqual(subject.title, .NativeErrorPage.Security.TitleLabel)
        XCTAssertEqual(subject.description, .NativeErrorPage.Security.BadCert.BadDomain.Description)
        XCTAssertEqual(subject.primaryButton, .goBack)
        XCTAssertNotNil(subject.advanced)
    }

    func testCertUnknownIssuer_showsUnknownIssuerPage() throws {
        let subject = try createSubject(type: .certUnknownIssuer)

        XCTAssertEqual(subject.title, .NativeErrorPage.Security.TitleLabel)
        XCTAssertTrue(subject.advanced?.summary.contains("example.com") ?? false)
        XCTAssertEqual(subject.primaryButton, .goBack)
        XCTAssertNotNil(subject.advanced)
    }

    func testCertExpired_showsExpiredPage() throws {
        let now = Date(timeIntervalSince1970: 0)
        let subject = try createSubject(type: .certExpired, now: now)

        XCTAssertEqual(subject.title, .NativeErrorPage.Security.TitleLabel)
        XCTAssertEqual(subject.description, .NativeErrorPage.Security.BadCert.Description)
        XCTAssertEqual(subject.advanced?.details, [String(
            format: .NativeErrorPage.Security.BadCert.DeviceClock,
            DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .short),
            DateFormatter.localizedString(from: now, dateStyle: .short, timeStyle: .none)
        )])
        XCTAssertEqual(subject.primaryButton, .goBack)
    }

    func testCertNotYetValid_showsNotYetValidPage() throws {
        let now = Date(timeIntervalSince1970: 0)
        let subject = try createSubject(type: .certNotYetValid, now: now)

        XCTAssertEqual(subject.title, .NativeErrorPage.Security.TitleLabel)
        XCTAssertEqual(subject.description, .NativeErrorPage.Security.BadCert.Description)
        XCTAssertEqual(subject.advanced?.details, [String(
            format: .NativeErrorPage.Security.BadCert.DeviceClock,
            DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .short),
            DateFormatter.localizedString(from: now, dateStyle: .short, timeStyle: .none)
        )])
        XCTAssertEqual(subject.primaryButton, .goBack)
    }

    func testErrorCode_isPassedThrough() throws {
        let subject = try createSubject(type: .generic, errorCode: NSURLErrorCannotFindHost)

        XCTAssertEqual(subject.errorCode, String(format: .NativeErrorPage.ErrorCodeLabel, String(NSURLErrorCannotFindHost)))
    }

    // MARK: - Helpers

    private func createSubject(
        type: NativeErrorPageType,
        errorCode: Int = -1,
        certificateData: Data? = nil,
        now: Date = Date()
    ) throws -> NativeErrorPageModel {
        let errorPage = try XCTUnwrap(NativeErrorPageURL.make(type: type,
                                                              originalURL: originalURL,
                                                              errorCode: errorCode,
                                                              certificateData: certificateData))
        return NativeErrorPageModel(errorPage: errorPage, now: now)
    }
}
