// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import WebKit
import Shared

@testable import Client

final class ErrorPageHandlerTests: XCTestCase {
    private struct MockCellularDataStateProvider: CellularDataStateProvider {
        let isRestricted: Bool
    }

    override func setUp() async throws {
        try await super.setUp()
        await DependencyHelperMock().bootstrapDependencies()
    }

    func testSystemCellularDataStateProvider_sharedInstance_isStableAcrossReloads() {
        let firstLoadProvider = SystemCellularDataStateProvider.shared
        let reloadedPageProvider = SystemCellularDataStateProvider.shared

        XCTAssertTrue(firstLoadProvider === reloadedPageProvider)
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try super.tearDownWithError()
    }

    @MainActor
    func testResponseForErrorWebPage_withCertificateErrorWithoutCertErrorQuery_usesFallbackAndDoesNotCrash() {
        assertErrorPageContainsCertError(
            networkErrorCode: NSURLErrorServerCertificateUntrusted,
            certErrorQuery: nil,
            expectedCertError: certErrorUnknownIssuer
        )
    }

    @MainActor
    func testResponseForErrorWebPage_withCertErrorQuery_usesProvidedValue() {
        assertErrorPageContainsCertError(
            networkErrorCode: NSURLErrorServerCertificateUntrusted,
            certErrorQuery: certErrorExpired,
            expectedCertError: certErrorExpired
        )
    }

    @MainActor
    func testResponseForErrorWebPage_withBadDateErrorWithoutCertErrorQuery_usesExpiredFallback() {
        assertErrorPageContainsCertError(
            networkErrorCode: NSURLErrorServerCertificateHasBadDate,
            certErrorQuery: nil,
            expectedCertError: certErrorExpired
        )
    }

    @MainActor
    func testLoadPage_withCertificateErrorWithoutUnderlyingError_stillAddsCertErrorQuery() throws {
        let subject = ErrorPageHelper(certStore: nil)
        let webView = MockTabWebView(
            frame: .zero,
            configuration: WKWebViewConfiguration(),
            windowUUID: .XCTestDefaultUUID,
            certStore: makeProfile().certStore
        )
        let failingURL = URL(string: "https://expired.badssl.com/")!
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorServerCertificateUntrusted)

        subject.loadPage(error, forUrl: failingURL, inWebView: webView)

        let loadedURL = try XCTUnwrap(webView.loadedRequest?.url)
        let components = URLComponents(url: loadedURL, resolvingAgainstBaseURL: false)
        let certError = components?.queryItems?.first(where: { $0.name == certErrorQueryParam })?.value
        XCTAssertEqual(certError, certErrorUnknownIssuer)
    }

    @MainActor
    func testLoadPage_withOfflineErrorAndRestrictedCellularData_showsCellularDataGuidance() throws {
        setupNimbusNativeErrorPageTesting(isEnabled: false)
        setupNimbusCellularDataRestrictedErrorPageTesting(isEnabled: true)
        let subject = ErrorPageHelper(
            certStore: nil,
            cellularDataStateProvider: MockCellularDataStateProvider(isRestricted: true)
        )
        let webView = MockTabWebView(
            frame: .zero,
            configuration: WKWebViewConfiguration(),
            windowUUID: .XCTestDefaultUUID,
            certStore: makeProfile().certStore
        )
        let failingURL = URL(string: "https://example.com/")!
        let error = NSError(
            domain: NSURLErrorDomain,
            code: NSURLErrorNotConnectedToInternet,
            userInfo: [NSURLErrorFailingURLErrorKey: failingURL]
        )

        subject.loadPage(error, forUrl: failingURL, inWebView: webView)

        let loadedURL = try XCTUnwrap(webView.loadedRequest?.url)
        let components = URLComponents(url: loadedURL, resolvingAgainstBaseURL: false)
        XCTAssertEqual(
            components?.queryItems?.first(where: { $0.name == "cellularDataRestricted" })?.value,
            "true"
        )

        let response = ErrorPageHandler().responseForErrorWebPage(request: URLRequest(url: loadedURL))
        let html = try XCTUnwrap(response.flatMap { String(data: $0.1, encoding: .utf8) })
        XCTAssertTrue(html.contains(String(
            format: .NativeErrorPage.Legacy.CellularDataRestricted.TitleLabel,
            AppName.shortName.rawValue
        )))
        XCTAssertTrue(html.contains(String(
            format: .NativeErrorPage.Legacy.CellularDataRestricted.Description,
            AppName.shortName.rawValue
        )))
    }

    @MainActor
    func testResponseForErrorWebPage_withRestrictedCellularDataAndFeatureDisabled_usesDefaultContent() throws {
        setupNimbusNativeErrorPageTesting(isEnabled: true)
        setupNimbusCellularDataRestrictedErrorPageTesting(isEnabled: false)
        let errorURL = try XCTUnwrap(URL(string: "\(InternalURL.baseUrl)/\(InternalURL.Path.errorpage.rawValue)" +
            "?url=https%3A%2F%2Fexample.com%2F&code=\(NSURLErrorNotConnectedToInternet)" +
            "&description=Offline&domain=NSURLErrorDomain&cellularDataRestricted=true"))

        let response = ErrorPageHandler().responseForErrorWebPage(request: URLRequest(url: errorURL))
        let html = try XCTUnwrap(response.flatMap { String(data: $0.1, encoding: .utf8) })

        XCTAssertFalse(html.contains(String.NativeErrorPage.Legacy.CellularDataRestricted.TitleLabel))
        XCTAssertFalse(html.contains(String.NativeErrorPage.Legacy.CellularDataRestricted.Description))
    }

    @MainActor
    func testLoadPage_withRestrictedCellularDataAndFeatureDisabled_keepsDefaultErrorPage() throws {
        setupNimbusNativeErrorPageTesting(isEnabled: true)
        setupNimbusCellularDataRestrictedErrorPageTesting(isEnabled: false)
        let subject = ErrorPageHelper(
            certStore: nil,
            cellularDataStateProvider: MockCellularDataStateProvider(isRestricted: true)
        )
        let webView = MockTabWebView(
            frame: .zero,
            configuration: WKWebViewConfiguration(),
            windowUUID: .XCTestDefaultUUID,
            certStore: makeProfile().certStore
        )
        let failingURL = URL(string: "https://example.com/")!
        let error = NSError(
            domain: NSURLErrorDomain,
            code: NSURLErrorNotConnectedToInternet,
            userInfo: [NSURLErrorFailingURLErrorKey: failingURL]
        )

        subject.loadPage(error, forUrl: failingURL, inWebView: webView)

        let loadedURL = try XCTUnwrap(webView.loadedRequest?.url)
        let components = URLComponents(url: loadedURL, resolvingAgainstBaseURL: false)
        XCTAssertNil(components?.queryItems?.first(where: { $0.name == "cellularDataRestricted" }))
    }

    @MainActor
    func testLoadPage_withOfflineErrorAndAvailableCellularData_keepsDefaultErrorPage() throws {
        setupNimbusCellularDataRestrictedErrorPageTesting(isEnabled: true)
        let subject = ErrorPageHelper(
            certStore: nil,
            cellularDataStateProvider: MockCellularDataStateProvider(isRestricted: false)
        )
        let webView = MockTabWebView(
            frame: .zero,
            configuration: WKWebViewConfiguration(),
            windowUUID: .XCTestDefaultUUID,
            certStore: makeProfile().certStore
        )
        let failingURL = URL(string: "https://example.com/")!
        let error = NSError(
            domain: NSURLErrorDomain,
            code: NSURLErrorNotConnectedToInternet,
            userInfo: [NSURLErrorFailingURLErrorKey: failingURL]
        )

        subject.loadPage(error, forUrl: failingURL, inWebView: webView)

        let loadedURL = try XCTUnwrap(webView.loadedRequest?.url)
        let components = URLComponents(url: loadedURL, resolvingAgainstBaseURL: false)
        XCTAssertNil(components?.queryItems?.first(where: { $0.name == "cellularDataRestricted" }))
    }

    // MARK: - HTML injection

    @MainActor
    func testResponseForErrorWebPage_withHTMLInDescription_escapesIt() throws {
        let html = try errorPageHTML(query: [
            "code": "0",
            "domain": "WebKitServiceWorker",
            "description": "</title><script>alert(1)</script><title>"
        ])

        XCTAssertFalse(html.contains("<script>alert(1)</script>"))
        XCTAssertTrue(html.contains("&lt;/title&gt;&lt;script&gt;alert(1)&lt;/script&gt;&lt;title&gt;"))
    }

    @MainActor
    func testResponseForErrorWebPage_withHTMLInCertError_escapesIt() throws {
        let html = try errorPageHTML(query: [
            "code": "\(NSURLErrorServerCertificateUntrusted)",
            "domain": NSURLErrorDomain,
            "description": "SSL error",
            certErrorQueryParam: "<img src=x onerror=alert(1)>"
        ])

        XCTAssertFalse(html.contains("<img src=x onerror=alert(1)>"))
        XCTAssertTrue(html.contains("&lt;img src=x onerror=alert(1)&gt;"))
    }

    @MainActor
    func testResponseForErrorWebPage_withPlaceholderInDescription_doesNotExpandIt() throws {
        let html = try errorPageHTML(query: [
            "code": "\(NSURLErrorTimedOut)",
            "domain": NSURLErrorDomain,
            "description": "%actions%"
        ])

        XCTAssertTrue(html.contains("<title>%actions%</title>"))
    }

    @MainActor
    func testResponseForErrorWebPage_withCertificateError_usesDeviceWidthViewport() throws {
        let html = try errorPageHTML(query: [
            "code": "\(NSURLErrorServerCertificateUntrusted)",
            "domain": NSURLErrorDomain,
            "description": "SSL error"
        ])

        XCTAssertTrue(html.contains("id=\"advancedButton\""))
        XCTAssertTrue(html.contains(deviceWidthViewport))
    }

    @MainActor
    func testResponseForErrorWebPage_withNetworkError_usesDeviceWidthViewport() throws {
        let html = try errorPageHTML(query: [
            "code": "\(NSURLErrorTimedOut)",
            "domain": NSURLErrorDomain,
            "description": "Timed out"
        ])

        XCTAssertFalse(html.contains("id=\"advancedButton\""))
        XCTAssertTrue(html.contains(deviceWidthViewport))
    }

    // MARK: - Stale message check

    func testIsSameDocument_ignoresFragment() throws {
        let errorURL = try XCTUnwrap(URL(string: "internal://local/errorpage?code=-1202&url=https%3A%2F%2Fa.com"))
        let withFragment = try XCTUnwrap(URL(string: "internal://local/errorpage?code=-1202&url=https%3A%2F%2Fa.com#"))

        XCTAssertTrue(ErrorPageHelper.isSameDocument(withFragment, errorURL))
    }

    func testIsSameDocument_withDifferentURL_returnsFalse() throws {
        let errorURL = try XCTUnwrap(URL(string: "internal://local/errorpage?code=-1202&url=https%3A%2F%2Fa.com"))
        let otherSite = try XCTUnwrap(URL(string: "https://b.com/"))

        XCTAssertFalse(ErrorPageHelper.isSameDocument(otherSite, errorURL))
    }
}

private extension ErrorPageHandlerTests {
    @MainActor
    func errorPageHTML(query: [String: String]) throws -> String {
        let baseURL = "\(InternalURL.baseUrl)/\(InternalURL.Path.errorpage.rawValue)"
        var components = try XCTUnwrap(URLComponents(string: baseURL))
        components.queryItems = [URLQueryItem(name: "url", value: "https://example.com/")]
            + query.map { URLQueryItem(name: $0.key, value: $0.value) }
        let url = try XCTUnwrap(components.url)
        let response = ErrorPageHandler().responseForErrorWebPage(request: URLRequest(url: url))
        return try XCTUnwrap(response.flatMap { String(data: $0.1, encoding: .utf8) })
    }

    var certErrorQueryParam: String { "certerror" }
    var deviceWidthViewport: String { "content=\"width=device-width, initial-scale=1" }
    var certErrorExpired: String { "SEC_ERROR_EXPIRED_CERTIFICATE" }
    var certErrorUnknownIssuer: String { "SEC_ERROR_UNKNOWN_ISSUER" }

    @MainActor
    func assertErrorPageContainsCertError(
        networkErrorCode: Int,
        certErrorQuery: String?,
        expectedCertError: String
    ) {
        let subject = ErrorPageHandler()
        let errorURL = makeErrorPageURL(networkErrorCode: networkErrorCode, certErrorQuery: certErrorQuery)

        let result = subject.responseForErrorWebPage(request: URLRequest(url: errorURL))

        XCTAssertNotNil(result)
        let html = String(data: result?.1 ?? Data(), encoding: .utf8)
        XCTAssertEqual(html?.contains(expectedCertError), true)
    }

    func makeErrorPageURL(networkErrorCode: Int, certErrorQuery: String?) -> URL {
        var urlString = "\(InternalURL.baseUrl)/\(InternalURL.Path.errorpage.rawValue)"
            + "?url=https%3A%2F%2Fexpired.badssl.com%2F"
            + "&code=\(networkErrorCode)"
            + "&description=SSL%20error"
            + "&domain=\(NSURLErrorDomain)"
        if let certErrorQuery {
            urlString += "&\(certErrorQueryParam)=\(certErrorQuery)"
        }
        return URL(string: urlString)!
    }

    func setupNimbusNativeErrorPageTesting(isEnabled: Bool) {
        FxNimbus.shared.features.nativeErrorPageFeature.with { _ in
            return NativeErrorPageFeature(enabled: isEnabled)
        }
    }

    func setupNimbusCellularDataRestrictedErrorPageTesting(isEnabled: Bool) {
        FxNimbus.shared.features.cellularDataRestrictedErrorPageFeature.with { _ in
            return CellularDataRestrictedErrorPageFeature(enabled: isEnabled)
        }
    }
}
