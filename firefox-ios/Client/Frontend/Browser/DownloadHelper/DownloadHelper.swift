// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import MobileCoreServices
import WebKit
import Shared

class DownloadHelper: NSObject {
    private let request: URLRequest
    private let preflightResponse: URLResponse
    private let cookieStore: WKHTTPCookieStore

    @MainActor
    static func requestDownload(url: URL, tab: Tab) {
        let safeUrl = url.absoluteString.replacingOccurrences(of: "'", with: "%27")
        tab.webView?.evaluateJavascriptInDefaultContentWorld(
            "window.__firefox__.download('\(safeUrl)', '\(UserScriptManager.appIdToken)')"
        )
        TelemetryWrapper.recordEvent(category: .action, method: .tap, object: .downloadLinkButton)
    }

    required init?(
        request: URLRequest?,
        response: URLResponse,
        cookieStore: WKHTTPCookieStore
    ) {
        guard let request = request else { return nil }

        self.cookieStore = cookieStore
        self.request = request
        self.preflightResponse = response
    }

    func shouldDownloadFile(canShowInWebView: Bool,
                            forceDownload: Bool,
                            isForMainFrame: Bool) -> Bool {
        let mimeType = preflightResponse.mimeType ?? MIMEType.OctetStream

        // Handles automatic Blob URL download
        if mimeType == MIMEType.OctetStream {
            return true
        }

        // Handles attachments downloads.
        if shouldDownloadAttachment() {
            return true
        }

        // Handles forced downloads && MIMETypes not supported on webview
        return !canShowInWebView || forceDownload
    }

    private func shouldDownloadAttachment() -> Bool {
        // Bugzilla #1976304; always respect content-disposition: attachment
        return ContentDisposition.isAttachment(preflightResponse)
    }

    @MainActor
    func downloadAlert(windowUUID: WindowUUID,
                       okAction: @MainActor @escaping (HTTPDownload) -> Void) -> UIAlertController? {
        var requestUrl = request.url
        if let url = requestUrl, url.scheme == "blob" {
            requestUrl = url.removeBlobFromUrl()
        }

        guard let host = requestUrl?.host else { return nil }

        guard let download = HTTPDownload(originWindow: windowUUID,
                                          cookieStore: cookieStore,
                                          preflightResponse: preflightResponse,
                                          request: request)
        else { return nil }

        // This size reflects the (possibly compressed) download size of the file, not necessarily its true size.
        // e.g. In the case of gzip content (FXIOS-9039)
        let expectedSize = download.totalBytesExpected.map {
            ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)
        }
        let message = expectedSize.map { "\($0) — \(host)" } ?? host

        let alert = AlertController(title: download.filename, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: .OpenInDownloadHelperAlertDownloadNow, style: .default) { _ in
            okAction(download)
            TelemetryWrapper.recordEvent(category: .action, method: .tap, object: .downloadNowButton)
        }, accessibilityIdentifier: AccessibilityIdentifiers.Alert.downloadNow)
        alert.addAction(UIAlertAction(title: .CancelString, style: .cancel),
                        accessibilityIdentifier: AccessibilityIdentifiers.Alert.downloadCancel)
        return alert
    }
}
