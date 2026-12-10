// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

enum NativeErrorPageCodeMapper {
    static func name(for errorPage: NativeErrorPageURL) -> String {
        switch errorPage.type {
        // These are cert errors we classify ourselves so name them by page type
        case .certBadDomain:
            return "SSL_ERROR_BAD_CERT_DOMAIN"
        case .certUnknownIssuer:
            return "SEC_ERROR_UNKNOWN_ISSUER"
        case .certExpired:
            return "SEC_ERROR_EXPIRED_CERTIFICATE"
        case .certNotYetValid:
            return "MOZILLA_PKIX_ERROR_NOT_YET_VALID_CERTIFICATE"

        // Everything else translates Apple's code to the Firefox equivalent
        case .noInternet, .vpn, .noResponse, .wayback, .badCert, .generic:
            return Gecko(forAppleCode: errorPage.errorCode)
        }
    }

    private static func Gecko(forAppleCode code: Int) -> String {
        switch code {
        case NSURLErrorNotConnectedToInternet,
             NSURLErrorDataNotAllowed,
             NSURLErrorInternationalRoamingOff,
             NSURLErrorCallIsActive:
            return "NS_ERROR_OFFLINE"
        case NSURLErrorCannotConnectToHost:
            return "NS_ERROR_CONNECTION_REFUSED"
        case NSURLErrorTimedOut:
            return "NS_ERROR_NET_TIMEOUT"
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed:
            return "NS_ERROR_UNKNOWN_HOST"
        case NSURLErrorZeroByteResource:
            return "NS_ERROR_NET_EMPTY_RESPONSE"
        case NSURLErrorBadServerResponse:
            return "NS_ERROR_CORRUPTED_CONTENT"
        case NSURLErrorNetworkConnectionLost:
            return "NS_ERROR_NET_RESET"
        case NSURLErrorHTTPTooManyRedirects:
            return "NS_ERROR_REDIRECT_LOOP"
        case NSURLErrorBadURL:
            return "NS_ERROR_MALFORMED_URI"
        case NSURLErrorUnsupportedURL:
            return "NS_ERROR_UNKNOWN_PROTOCOL"
        case NSURLErrorCannotLoadFromNetwork:
            return "NS_ERROR_DOCUMENT_NOT_CACHED"
        case NSURLErrorSecureConnectionFailed:
            return "SSL_ERROR_NO_CYPHER_OVERLAP"
        // No Gecko equivalent show Apple's code
        default:
            return String(code)
        }
    }
}
