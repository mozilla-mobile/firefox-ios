// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

enum NativeErrorPageCodeMapper {
    static func name(for errorPage: NativeErrorPageURL) -> String {
        switch errorPage.type {
        case .noInternet:
            return "NS_ERROR_OFFLINE"
        case .vpn:
            return "NS_ERROR_CONNECTION_REFUSED"
        case .certBadDomain:
            return "SSL_ERROR_BAD_CERT_DOMAIN"
        case .certUnknownIssuer:
            return "SEC_ERROR_UNKNOWN_ISSUER"
        case .certExpired:
            return "SEC_ERROR_EXPIRED_CERTIFICATE"
        case .certNotYetValid:
            return "MOZILLA_PKIX_ERROR_NOT_YET_VALID_CERTIFICATE"

        // Covers more than one error, so the error code decides the name
        case .noResponse:
            switch errorPage.errorCode {
            case NSURLErrorZeroByteResource:
                return "NS_ERROR_NET_EMPTY_RESPONSE"
            case NSURLErrorBadServerResponse:
                return "NS_ERROR_CORRUPTED_CONTENT"
            case NSURLErrorNetworkConnectionLost:
                return "NS_ERROR_NET_RESET"
            default:
                return String(errorPage.errorCode)
            }

        // No specific Gecko equivalent for now we will just use the apple error code
        case .badCert, .wayback, .generic:
            return String(errorPage.errorCode)
        }
    }
}
