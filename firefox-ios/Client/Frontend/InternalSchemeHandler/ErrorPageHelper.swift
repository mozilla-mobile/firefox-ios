// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import WebKit
import GCDWebServers
import Shared
import Storage

private let MozDomain = "mozilla"
private let MozErrorDownloadsNotEnabled = 100
private let MessageOpenInSafari = "openInSafari"
private let MessageCertVisitOnce = "certVisitOnce"
private let ErrorPageBadCertParam = "badcert"
private let ErrorPageCertErrorParam = "certerror"
private let ErrorPageCellularDataRestrictedParam = "cellularDataRestricted"
private let PeerCertificateChainKey = "NSErrorPeerCertificateChainKey"
private let StreamErrorCodeKey = "_kCFStreamErrorCodeKey"

struct CertErrorsMapping {
    // Error codes copied from Gecko. The ints corresponding to these codes were determined
    // by inspecting the NSError in each of these cases.
    // TODO: FXIOS-15970 This impacts the NativeErrorPageHelper too, once ErrorPageHelper is fully replaced,
    // we should move this code over there.
    enum GeckoCode: Int {
        case unknownIssuer = -9813
        case expiredCertificate = -9814
        case badCertDomain = -9843

        var description: String {
            switch self {
            case .unknownIssuer: return "SEC_ERROR_UNKNOWN_ISSUER"
            case .expiredCertificate: return "SEC_ERROR_EXPIRED_CERTIFICATE"
            case .badCertDomain: return "SSL_ERROR_BAD_CERT_DOMAIN"
            }
        }
    }

    // Cert errors may be reported inconsistently across iOS versions.
    // `_kCFStreamErrorCodeKey` can be absent on iOS 26.4. In that case we only
    // have NSURLErrorDomain codes, so map them to the closest legacy cert code.
    let certErrors = [
        NSURLErrorServerCertificateUntrusted,
        NSURLErrorServerCertificateHasBadDate,
        NSURLErrorServerCertificateHasUnknownRoot,
        NSURLErrorServerCertificateNotYetValid
    ]

    let errorMapping: [Int: GeckoCode] = [
        NSURLErrorServerCertificateUntrusted: .unknownIssuer,
        NSURLErrorServerCertificateHasUnknownRoot: .unknownIssuer,
        NSURLErrorServerCertificateHasBadDate: .expiredCertificate,
        NSURLErrorServerCertificateNotYetValid: .expiredCertificate
    ]
}

private let legacyCertErrors = CertErrorsMapping()

private func certErrorFromNetworkErrorCode(_ networkErrorCode: Int) -> String {
    guard let geckoCode = legacyCertErrors.errorMapping[networkErrorCode] else {
        assertionFailure("Missing legacy cert mapping for NSURLErrorDomain code: \(networkErrorCode)")
        return CertErrorsMapping.GeckoCode.unknownIssuer.description
    }
    return geckoCode.description
}

private func certFromErrorURL(_ url: URL) -> SecCertificate? {
    func getCert(_ url: URL) -> SecCertificate? {
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if let encodedCert = components?.queryItems?.first(where: { $0.name == ErrorPageBadCertParam })?.value,
            let certData = Data(base64Encoded: encodedCert, options: []) {
            return SecCertificateCreateWithData(nil, certData as CFData)
        }
        return nil
    }

    let result = getCert(url)
    if result != nil {
        return result
    }

    // Fallback case when the error url is nested, this happens when restoring an error url,
    // it will be inside a 'sessionrestore' url.
    if let internalUrl = InternalURL(url), let url = internalUrl.extractedUrlParam {
        return getCert(url)
    }
    return nil
}

private func cfErrorToName(_ err: CFNetworkErrors) -> String {
    switch err {
    case .cfHostErrorHostNotFound: return "CFHostErrorHostNotFound"
    case .cfHostErrorUnknown: return "CFHostErrorUnknown"
    case .cfsocksErrorUnknownClientVersion: return "CFSOCKSErrorUnknownClientVersion"
    case .cfsocksErrorUnsupportedServerVersion: return "CFSOCKSErrorUnsupportedServerVersion"
    case .cfsocks4ErrorRequestFailed: return "CFSOCKS4ErrorRequestFailed"
    case .cfsocks4ErrorIdentdFailed: return "CFSOCKS4ErrorIdentdFailed"
    case .cfsocks4ErrorIdConflict: return "CFSOCKS4ErrorIdConflict"
    case .cfsocks4ErrorUnknownStatusCode: return "CFSOCKS4ErrorUnknownStatusCode"
    case .cfsocks5ErrorBadState: return "CFSOCKS5ErrorBadState"
    case .cfsocks5ErrorBadResponseAddr: return "CFSOCKS5ErrorBadResponseAddr"
    case .cfsocks5ErrorBadCredentials: return "CFSOCKS5ErrorBadCredentials"
    case .cfsocks5ErrorUnsupportedNegotiationMethod: return "CFSOCKS5ErrorUnsupportedNegotiationMethod"
    case .cfsocks5ErrorNoAcceptableMethod: return "CFSOCKS5ErrorNoAcceptableMethod"
    case .cfftpErrorUnexpectedStatusCode: return "CFFTPErrorUnexpectedStatusCode"
    case .cfErrorHTTPAuthenticationTypeUnsupported: return "CFErrorHTTPAuthenticationTypeUnsupported"
    case .cfErrorHTTPBadCredentials: return "CFErrorHTTPBadCredentials"
    case .cfErrorHTTPConnectionLost: return "CFErrorHTTPConnectionLost"
    case .cfErrorHTTPParseFailure: return "CFErrorHTTPParseFailure"
    case .cfErrorHTTPRedirectionLoopDetected: return "CFErrorHTTPRedirectionLoopDetected"
    case .cfErrorHTTPBadURL: return "CFErrorHTTPBadURL"
    case .cfErrorHTTPProxyConnectionFailure: return "CFErrorHTTPProxyConnectionFailure"
    case .cfErrorHTTPBadProxyCredentials: return "CFErrorHTTPBadProxyCredentials"
    case .cfErrorPACFileError: return "CFErrorPACFileError"
    case .cfErrorPACFileAuth: return "CFErrorPACFileAuth"
    case .cfErrorHTTPSProxyConnectionFailure: return "CFErrorHTTPSProxyConnectionFailure"
    // swiftlint:disable line_length
    case .cfStreamErrorHTTPSProxyFailureUnexpectedResponseToCONNECTMethod: return "CFStreamErrorHTTPSProxyFailureUnexpectedResponseToCONNECTMethod"
    // swiftlint:enable line_length

    case .cfurlErrorBackgroundSessionInUseByAnotherProcess: return "CFURLErrorBackgroundSessionInUseByAnotherProcess"
    case .cfurlErrorBackgroundSessionWasDisconnected: return "CFURLErrorBackgroundSessionWasDisconnected"
    case .cfurlErrorUnknown: return "CFURLErrorUnknown"
    case .cfurlErrorCancelled: return "CFURLErrorCancelled"
    case .cfurlErrorBadURL: return "CFURLErrorBadURL"
    case .cfurlErrorTimedOut: return "CFURLErrorTimedOut"
    case .cfurlErrorUnsupportedURL: return "CFURLErrorUnsupportedURL"
    case .cfurlErrorCannotFindHost: return "CFURLErrorCannotFindHost"
    case .cfurlErrorCannotConnectToHost: return "CFURLErrorCannotConnectToHost"
    case .cfurlErrorNetworkConnectionLost: return "CFURLErrorNetworkConnectionLost"
    case .cfurlErrorDNSLookupFailed: return "CFURLErrorDNSLookupFailed"
    case .cfurlErrorHTTPTooManyRedirects: return "CFURLErrorHTTPTooManyRedirects"
    case .cfurlErrorResourceUnavailable: return "CFURLErrorResourceUnavailable"
    case .cfurlErrorNotConnectedToInternet: return "CFURLErrorNotConnectedToInternet"
    case .cfurlErrorRedirectToNonExistentLocation: return "CFURLErrorRedirectToNonExistentLocation"
    case .cfurlErrorBadServerResponse: return "CFURLErrorBadServerResponse"
    case .cfurlErrorUserCancelledAuthentication: return "CFURLErrorUserCancelledAuthentication"
    case .cfurlErrorUserAuthenticationRequired: return "CFURLErrorUserAuthenticationRequired"
    case .cfurlErrorZeroByteResource: return "CFURLErrorZeroByteResource"
    case .cfurlErrorCannotDecodeRawData: return "CFURLErrorCannotDecodeRawData"
    case .cfurlErrorCannotDecodeContentData: return "CFURLErrorCannotDecodeContentData"
    case .cfurlErrorCannotParseResponse: return "CFURLErrorCannotParseResponse"
    case .cfurlErrorInternationalRoamingOff: return "CFURLErrorInternationalRoamingOff"
    case .cfurlErrorCallIsActive: return "CFURLErrorCallIsActive"
    case .cfurlErrorDataNotAllowed: return "CFURLErrorDataNotAllowed"
    case .cfurlErrorRequestBodyStreamExhausted: return "CFURLErrorRequestBodyStreamExhausted"
    case .cfurlErrorFileDoesNotExist: return "CFURLErrorFileDoesNotExist"
    case .cfurlErrorFileIsDirectory: return "CFURLErrorFileIsDirectory"
    case .cfurlErrorNoPermissionsToReadFile: return "CFURLErrorNoPermissionsToReadFile"
    case .cfurlErrorDataLengthExceedsMaximum: return "CFURLErrorDataLengthExceedsMaximum"
    case .cfurlErrorSecureConnectionFailed: return "CFURLErrorSecureConnectionFailed"
    case .cfurlErrorServerCertificateHasBadDate: return "CFURLErrorServerCertificateHasBadDate"
    case .cfurlErrorServerCertificateUntrusted: return "CFURLErrorServerCertificateUntrusted"
    case .cfurlErrorServerCertificateHasUnknownRoot: return "CFURLErrorServerCertificateHasUnknownRoot"
    case .cfurlErrorServerCertificateNotYetValid: return "CFURLErrorServerCertificateNotYetValid"
    case .cfurlErrorClientCertificateRejected: return "CFURLErrorClientCertificateRejected"
    case .cfurlErrorClientCertificateRequired: return "CFURLErrorClientCertificateRequired"
    case .cfurlErrorCannotLoadFromNetwork: return "CFURLErrorCannotLoadFromNetwork"
    case .cfurlErrorCannotCreateFile: return "CFURLErrorCannotCreateFile"
    case .cfurlErrorCannotOpenFile: return "CFURLErrorCannotOpenFile"
    case .cfurlErrorCannotCloseFile: return "CFURLErrorCannotCloseFile"
    case .cfurlErrorCannotWriteToFile: return "CFURLErrorCannotWriteToFile"
    case .cfurlErrorCannotRemoveFile: return "CFURLErrorCannotRemoveFile"
    case .cfurlErrorCannotMoveFile: return "CFURLErrorCannotMoveFile"
    case .cfurlErrorDownloadDecodingFailedMidStream: return "CFURLErrorDownloadDecodingFailedMidStream"
    case .cfurlErrorDownloadDecodingFailedToComplete: return "CFURLErrorDownloadDecodingFailedToComplete"

    case .cfhttpCookieCannotParseCookieFile: return "CFHTTPCookieCannotParseCookieFile"
    case .cfNetServiceErrorUnknown: return "CFNetServiceErrorUnknown"
    case .cfNetServiceErrorCollision: return "CFNetServiceErrorCollision"
    case .cfNetServiceErrorNotFound: return "CFNetServiceErrorNotFound"
    case .cfNetServiceErrorInProgress: return "CFNetServiceErrorInProgress"
    case .cfNetServiceErrorBadArgument: return "CFNetServiceErrorBadArgument"
    case .cfNetServiceErrorCancel: return "CFNetServiceErrorCancel"
    case .cfNetServiceErrorInvalid: return "CFNetServiceErrorInvalid"
    case .cfNetServiceErrorTimeout: return "CFNetServiceErrorTimeout"
    case .cfNetServiceErrorDNSServiceFailure: return "CFNetServiceErrorDNSServiceFailure"
    default: return "Unknown"
    }
}

final class ErrorPageHandler: InternalSchemeResponse, FeatureFlaggable {
    static let path = InternalURL.Path.errorpage.rawValue
    // When nativeErrorPage feature flag is true, only create
    // html page with gray background similar to homepage or private homepage.
    // TODO: responseForErrorWebPage() will be removed in future with rest of the old error page code.

    @MainActor
    func response(forRequest request: URLRequest, useOldErrorPage: Bool) -> (URLResponse, Data)? {
        guard let url = request.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = components.valueForQuery("code"),
              Int(code) != nil else {
            return nil
        }

        if featureFlagsProvider.isEnabled(.nativeErrorPage) && !useOldErrorPage {
            return responseForNativeErrorPage(request: request)
        } else {
            return responseForErrorWebPage(request: request)
        }
    }

    @MainActor
    func responseForNativeErrorPage(request: URLRequest) -> (URLResponse, Data)? {
        guard let url = request.url else { return nil }
        let response = InternalSchemeHandler.response(forUrl: url)
        // Blank page with a color matching the background of the panels which
        // is displayed for a split-second until the panel shows.
        let html = """
            <!DOCTYPE html>
            <html>
              <body></body>
            </html>
        """
        guard let data = html.data(using: .utf8) else { return nil }
        return (response, data)
    }

    @MainActor
    func responseForErrorWebPage(request: URLRequest) -> (URLResponse, Data)? {
        guard let requestUrl = request.url,
              let originalUrl = InternalURL(requestUrl)?.originalURLFromErrorPage
        else { return nil }

        guard let url = request.url,
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let code = components.valueForQuery("code"),
            let errCode = Int(code),
            let errDescription = components.valueForQuery("description"),
            let errURLDomain = originalUrl.host,
            var errDomain = components.valueForQuery("domain") else {
                return nil
        }

        var asset = Bundle.main.path(forResource: "NetError", ofType: "html")
        // Plain text values, HTML-escaped on substitution. Some of them come from web content
        // (e.g. a Service Worker can choose the error description), so they must never be treated as markup.
        var variables = [
            "error_code": "\(errCode)",
            "error_title": errDescription,
            "short_description": errDomain,
            ]
        // Markup built by the app, substituted as is. Any dynamic value in it must be escaped first.
        var htmlVariables = [String: String]()

        let offlineErrorCode = Int(CFNetworkErrors.cfurlErrorNotConnectedToInternet.rawValue)
        let isCellularDataRestricted = featureFlagsProvider.isEnabled(.cellularDataRestrictedErrorPage)
            && errCode == offlineErrorCode
            && components.valueForQuery(ErrorPageCellularDataRestrictedParam) == "true"
        if isCellularDataRestricted {
            variables["error_title"] = String(
                format: .NativeErrorPage.Legacy.CellularDataRestricted.TitleLabel,
                AppName.shortName.rawValue
            )
            variables["short_description"] = String(
                format: .NativeErrorPage.Legacy.CellularDataRestricted.Description,
                AppName.shortName.rawValue
            )
        }

        let tryAgain: String = .ErrorPageTryAgain
        // swiftlint:disable line_length
        var actions = "<script>function reloader() { location.replace((new URL(location.href)).searchParams.get(\"url\")); }" +
                    "</script><button onclick='reloader()'>\(tryAgain)</button>"
        // swiftlint:enable line_length

        if errDomain == kCFErrorDomainCFNetwork as String {
            if let code = CFNetworkErrors(rawValue: Int32(errCode)) {
                errDomain = cfErrorToName(code)
            }
        } else if errDomain == MozDomain {
            if errCode == MozErrorDownloadsNotEnabled {
                let downloadInSafari: String = .ErrorPageOpenInSafari

                // Overwrite the normal try-again action.
                actions = "<button onclick='webkit.messageHandlers.errorPageHelperMessageManager.postMessage({type: \"\(MessageOpenInSafari)\"})'>\(downloadInSafari)</button>"
            }
            errDomain = ""
        } else if legacyCertErrors.certErrors.contains(errCode) {
            let certError = components.valueForQuery(ErrorPageCertErrorParam)
                ?? certErrorFromNetworkErrorCode(errCode)

            asset = Bundle.main.path(forResource: "CertError", ofType: "html")
            actions = "<button onclick='history.back()'>\(String.ErrorPagesGoBackButton)</button>"
            variables["error_title"] = .ErrorPagesCertWarningTitle
            variables["cert_error"] = certError
            htmlVariables["long_description"] = String(
                format: .ErrorPagesCertWarningDescription,
                "<b>\(errURLDomain.htmlEntityEncodedString)</b>"
            )
            variables["advanced_button"] = .ErrorPagesAdvancedButton
            variables["warning_description"] = .ErrorPagesCertWarningDescription
            variables["warning_advanced1"] = .ErrorPagesAdvancedWarning1
            variables["warning_advanced2"] = .ErrorPagesAdvancedWarning2
            htmlVariables["warning_actions"] =
                "<p><a id='\(UserScriptManager.appIdToken)__firefox__visitOnce' href='#'>\(String.ErrorPagesVisitOnceButton)</a></p>"
        }

        htmlVariables["actions"] = actions

        let response = InternalSchemeHandler.response(forUrl: originalUrl)
        guard let file = asset, var html = try? String(contentsOfFile: file) else {
            assertionFailure("Error unwrapping html from file contents")
            return nil
        }

        // App markup first, escaped text last, so a placeholder inside a text value
        // can never be expanded into markup.
        let substitutions = htmlVariables.map { ($0.key, $0.value) }
            + variables.map { ($0.key, $0.value.htmlEntityEncodedString) }
        substitutions.forEach { (arg, value) in
            html = html.replacingOccurrences(of: "%\(arg)%", with: value)
        }

        guard let data = html.data(using: .utf8) else { return nil }
        return (response, data)
    }
}

class ErrorPageHelper: FeatureFlaggable {
    fileprivate weak var certStore: CertStore?
    private var logger: Logger
    private let cellularDataStateProvider: any CellularDataStateProvider

    init(certStore: CertStore?,
         logger: Logger = DefaultLogger.shared,
         cellularDataStateProvider: any CellularDataStateProvider = SystemCellularDataStateProvider.shared) {
        self.certStore = certStore
        self.logger = logger
        self.cellularDataStateProvider = cellularDataStateProvider
    }

    @MainActor
    func loadPage(_ error: NSError, forUrl url: URL, inWebView webView: WKWebView) {
        guard var components = URLComponents(string: "\(InternalURL.baseUrl)/\(ErrorPageHandler.path)" ) else { return }

        // Page has failed to load again, just return and keep showing the existing error page.
        if let webViewUrl = webView.url,
           let internalUrl = InternalURL(webViewUrl),
           internalUrl.originalURLFromErrorPage == url {
            return
        }

        var queryItems = [
            URLQueryItem(name: InternalURL.Param.url.rawValue, value: url.absoluteString),
            URLQueryItem(name: "code", value: String(error.code)),
            URLQueryItem(name: "domain", value: error.domain),
            URLQueryItem(name: "description", value: error.localizedDescription),
            // 'timestamp' is used for the js reload logic
            URLQueryItem(name: "timestamp", value: "\(Int(Date().timeIntervalSince1970 * 1000))")
        ]

        if featureFlagsProvider.isEnabled(.cellularDataRestrictedErrorPage) &&
            cellularDataStateProvider.isRestrictedOfflineError(error) {
            queryItems.append(URLQueryItem(name: ErrorPageCellularDataRestrictedParam, value: "true"))
        }

        // If this is an invalid certificate, show a certificate error allowing the
        // user to go back or continue. The certificate itself is encoded and added as
        // a query parameter to the error page URL; we then read the certificate from
        // the URL if the user wants to continue.
        // TODO: FXIOS-14569 — Investigate using SecTrustEvaluateWithError to evaluate TLS trust
        // errors instead of private APIs.
        if legacyCertErrors.certErrors.contains(error.code) {
            if let certChain = error.userInfo[PeerCertificateChainKey] as? [SecCertificate],
               let cert = certChain.first {
                let encodedCert = (SecCertificateCopyData(cert) as Data).base64EncodedString
                queryItems.append(URLQueryItem(name: ErrorPageBadCertParam, value: encodedCert))
            }

            let underlyingError = error.userInfo[NSUnderlyingErrorKey] as? NSError
            let certErrorCode = underlyingError?.userInfo[StreamErrorCodeKey] as? Int
            let certError = CertErrorsMapping.GeckoCode(rawValue: certErrorCode ?? Int.min)?.description
                ?? certErrorFromNetworkErrorCode(error.code)
            queryItems.append(URLQueryItem(name: ErrorPageCertErrorParam, value: certError))
        }

        components.queryItems = queryItems
        if let urlWithQuery = components.url {
            logger.log("An error page will show. Error code: \(error.code)",
                       level: .info,
                       category: .webview)

            TelemetryWrapper.shared.recordEvent(
                category: .information,
                method: .error,
                object: .webview,
                value: .webviewShowErrorPage,
                extras: [TelemetryWrapper.EventExtraKey.errorCode.rawValue: "\(error.code)"]
            )

            // A new page needs to be added to the history stack (i.e. the simple case
            // of trying to navigate to an url for the first time and it fails, without
            // pushing a page on the history stack, the webview will just show the
            // current page).
            webView.load(PrivilegedRequest(url: urlWithQuery) as URLRequest)
        }
    }
}

extension ErrorPageHelper: TabContentScript {
    static func name() -> String {
        return "ErrorPageHelper"
    }

    func scriptMessageHandlerNames() -> [String]? {
        return ["errorPageHelperMessageManager"]
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceiveScriptMessage message: WKScriptMessage
    ) {
        // The message is validated against the frame that posted it, but acted on through the web view.
        // Make sure the web view is still showing that error page, and hasn't navigated elsewhere since.
        guard message.frameInfo.isMainFrame,
              let errorURL = message.frameInfo.request.url,
              let currentURL = message.webView?.url,
              Self.isSameDocument(currentURL, errorURL),
              let internalUrl = InternalURL(errorURL),
              internalUrl.isErrorPage,
              let originalURL = internalUrl.originalURLFromErrorPage,
              let res = message.body as? [String: String],
              let type = res["type"] else {
            return
        }

        switch type {
        case MessageOpenInSafari:
            UIApplication.shared.open(originalURL, options: [:])
        case MessageCertVisitOnce:
            // User taps "visit anyway" for an untrusted connection
            if let cert = certFromErrorURL(errorURL),
               let origin = CertStore.origin(for: originalURL) {
                certStore?.addCertificate(cert, forOrigin: origin)
                // Note: webview.reload will not change the error URL back to the original URL
                message.webView?.replaceLocation(with: originalURL)
            }
        default:
            assertionFailure("Unknown error message")
        }
    }

    /// Compares two URLs ignoring their fragments, which can change without loading a new document.
    static func isSameDocument(_ lhs: URL, _ rhs: URL) -> Bool {
        guard var lhsComponents = URLComponents(url: lhs, resolvingAgainstBaseURL: false),
              var rhsComponents = URLComponents(url: rhs, resolvingAgainstBaseURL: false) else {
            return false
        }
        lhsComponents.fragment = nil
        rhsComponents.fragment = nil
        return lhsComponents == rhsComponents
    }
}

private extension URLComponents {
    // Return the first query parameter that matches
    func valueForQuery(_ param: String) -> String? {
        return self.queryItems?.first { $0.name == param }?.value
    }
}
