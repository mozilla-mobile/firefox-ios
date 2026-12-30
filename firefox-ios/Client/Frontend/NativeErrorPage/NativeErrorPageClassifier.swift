// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import X509

struct NativeErrorPageClassifier {
    private let noInternetErrorCodes = [
        NSURLErrorNotConnectedToInternet
    ]

    private let vpnErrorCodes = [
        NSURLErrorCannotConnectToHost
    ]

    private let noResponseErrorCodes = [
        NSURLErrorZeroByteResource,
        NSURLErrorBadServerResponse,
        NSURLErrorNetworkConnectionLost
    ]

    // iOS tends to return NSURLErrorServerCertificateUntrusted (-1202) for all cert
    // errors, I include the other cert error codes in the list as a safety measure
    private let certErrorCodes = [
        NSURLErrorServerCertificateUntrusted,
        NSURLErrorServerCertificateHasBadDate,
        NSURLErrorServerCertificateHasUnknownRoot,
        NSURLErrorServerCertificateNotYetValid
    ]

    let isWaybackEnabled: Bool
    let isVPNEnabled: Bool

    func type(for error: NSError, host: String? = nil) -> NativeErrorPageType {
        let code = error.code
        if noInternetErrorCodes.contains(code) {
            return .noInternet
        } else if isVPNEnabled && vpnErrorCodes.contains(code) {
            return .vpn
        } else if noResponseErrorCodes.contains(code) {
            return .noResponse
        } else if certErrorCodes.contains(code) {
            // iOS tends to report all cert errors as NSURLErrorServerCertificateUntrusted (-1202)
            // check the chain for the actual reason
            guard let host,
                  let certificateChain = error.userInfo["NSErrorPeerCertificateChainKey"] as? [SecCertificate]
            else { return .badCert }
            return certErrorType(certificateChain: certificateChain, host: host)
        } else if isWaybackEnabled && WaybackCodes.isWaybackCode(code) {
            return .wayback
        }
        return .generic
    }

    private func certErrorType(certificateChain: [SecCertificate], host: String) -> NativeErrorPageType {
        var trust: SecTrust?
        let policy = SecPolicyCreateSSL(true, host as CFString)
        guard !certificateChain.isEmpty,
              SecTrustCreateWithCertificates(certificateChain as CFArray, policy, &trust) == errSecSuccess,
              let trust
        else { return .badCert }

        // Only use what's on the device
        SecTrustSetNetworkFetchAllowed(trust, false)

        var error: CFError?
        guard !SecTrustEvaluateWithError(trust, &error), let error else { return .badCert }

        switch OSStatus(truncatingIfNeeded: CFErrorGetCode(error)) {
        case errSecHostNameMismatch:
            return .certBadDomain
        case errSecCertificateExpired, errSecCertificateNotValidYet:
            // iOS can report a certificate that isn't valid yet as expired, so check its start date ourselves
            guard let leaf = certificateChain.first,
                  let certificate = try? Certificate(derEncoded: Array(SecCertificateCopyData(leaf) as Data)),
                  Date() < certificate.notValidBefore
            else { return .certExpired }
            return .certNotYetValid
        case errSecNotTrusted, errSecCreateChainFailed:
            return .certUnknownIssuer
        default:
            return .badCert
        }
    }
}
