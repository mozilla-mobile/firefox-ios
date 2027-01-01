// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import MozillaAppServices

protocol MozAdsClientFactory {
    func createClient() -> MozAdsClient
}

final class DefaultMozAdsClientFactory: MozAdsClientFactory {
    func createClient() -> MozAdsClient {
        RustAdsClient.nimbusConfig = MozAdsNimbusConfig(FxNimbus.shared.features.adsClientStartup.value())
        if CoreBuildFlags.isUsingStagingUnifiedAdsAPI {
            return RustAdsClient.staging
        }
        return RustAdsClient.production
    }
}

extension MozAdsNimbusConfig {
    init(_ feature: AdsClientStartup) {
        self.init(
            booleanFlags: feature.booleanFlags,
            integerFlags: feature.integerFlags.mapValues { Int64($0) },
            stringFlags: feature.stringFlags
        )
    }
}
