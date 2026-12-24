// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Glean


// There is already a class AdsClient in FxAClient so we need to use a different name here.
public struct RustAdsClient {
    /// Must be set before the first access to `production` or `staging`, which read it once.
    public nonisolated(unsafe) static var nimbusConfig = MozAdsNimbusConfig()

    public static let production = build(environment: .prod)
    public static let staging = build(environment: .staging)

    private static func build(environment: MozAdsEnvironment) -> MozAdsClient {
        let cacheConfig = MozAdsCacheConfig(dbPath: getDatabaseURL(environment: environment), defaultCacheTtlSeconds: nil, maxSizeMib: nil)
        return MozAdsClientBuilder()
            .environment(environment: environment)
            .cacheConfig(cacheConfig: cacheConfig)
            .nimbusConfig(nimbusConfig: nimbusConfig)
            .telemetry(telemetry: AdsClientTelemetry())
            .build()
    }

    private init() { }

    private static func getDatabaseURL(environment: MozAdsEnvironment) -> String {
        let fileManager = FileManager.default
        let applicationSupportURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? fileManager.createDirectory(at: applicationSupportURL, withIntermediateDirectories: true)
        let dbName = environment == .prod ? "ads-client.db" : "ads-client-staging.db"
        return applicationSupportURL.appendingPathComponent(dbName).path
    }
}
