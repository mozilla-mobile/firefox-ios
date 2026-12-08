// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

enum NativeErrorPageType: String {
    case vpn
    case badCert
    case certBadDomain
    case certUnknownIssuer
    case certExpired
    case certNotYetValid
    case noInternet
    case noResponse
    case wayback
    case generic
}
