// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import WebKit

@MainActor
final class ReaderViewLoadingTests: XCTestCase {
    func test_loadingPage_whenContentBecomesAvailable_reloadsThePage() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "ReaderViewLoading", ofType: "html"))
        let reloadExpectation = expectation(description: "Loading page is requested a second time")
        let handler = ReaderViewLoadingSchemeHandler(html: try String(contentsOfFile: path, encoding: .utf8),
                                                     onReload: { reloadExpectation.fulfill() })
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(handler, forURLScheme: "readertest")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let url = try XCTUnwrap(URL(string: "readertest://app/reader-mode/page?url=https://example.com"))

        webView.load(URLRequest(url: url))

        wait(for: [reloadExpectation], timeout: 20)
        webView.stopLoading()
    }
}

/// Serves the loading page and reports the reader content as already cached.
private final class ReaderViewLoadingSchemeHandler: NSObject, WKURLSchemeHandler {
    private let html: String
    private let onReload: () -> Void
    private var pageRequestCount = 0

    init(html: String, onReload: @escaping () -> Void) {
        self.html = html
        self.onReload = onReload
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url,
              let response = HTTPURLResponse(url: url,
                                             statusCode: 200,
                                             httpVersion: nil,
                                             headerFields: ["Content-Type": "text/html; charset=utf-8"])
        else { return }

        var body = Data()
        if url.path == "/reader-mode/page" {
            pageRequestCount += 1
            // Only the first request gets the loading page, so the web view does not reload forever
            if pageRequestCount == 1 {
                body = Data(html.utf8)
            } else if pageRequestCount == 2 {
                onReload()
            }
        }

        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(body)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}
