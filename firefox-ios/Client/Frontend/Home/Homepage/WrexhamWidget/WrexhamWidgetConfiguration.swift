// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation

/// The views the widget's overflow menu switches between. Raw values match the widget's `#view=` hash values.
enum WrexhamWidgetView: String, CaseIterable, Sendable {
    case matches
    case fixtures
    case table
}

/// Where the web content of the Wrexham widget lives and what the native shell passes to it.
/// See `docs/host-integration.md` in mozilla/framed-widgets for the hash parameters.
struct WrexhamWidgetConfiguration: Hashable, Sendable {
    static let channel = "wrexhamafc_widget"
    /// The widget's match scenarios, the only ones the iOS web content renders so far.
    static let demoScenarios = [
        "upcoming", "live", "live-home", "second-half", "half-time", "full-time", "extra-time", "penalties",
        "delayed", "suspended", "postponed", "no-upcoming", "error-matches"
    ]

    let contentURL: URL
    let locale: String
    let region: String?
    /// Design scenario for demos (see `src/scenarios` in the widget). `nil` keeps whatever `contentURL` has, an empty
    /// string removes it so the widget uses real data.
    var scenario: String?

    /// Whether `scheme://host:port` is the content's origin. `port` is 0 for the scheme's default port, as in
    /// `WKSecurityOrigin`. Messages and navigations from anywhere else are ignored.
    func isOrigin(scheme: String, host: String, port: Int) -> Bool {
        return scheme == contentURL.scheme
            && host == contentURL.host
            && port == (contentURL.port ?? 0)
    }

    /// The scenario the widget will show, or an empty string for real data.
    var activeScenario: String {
        if let scenario { return scenario }
        let items = URLComponents(string: "?\(contentURL.fragment ?? "")")?.queryItems ?? []
        return items.first { $0.name == "scenario" }?.value ?? ""
    }

    /// The content URL with `locale`, `region`, and `view` merged into its fragment. Fragment items already in
    /// `contentURL` (for example `scenario=live` for QA) are kept.
    func url(for view: WrexhamWidgetView) -> URL {
        var components = URLComponents(url: contentURL, resolvingAgainstBaseURL: false)
        components?.fragment = fragment(for: view)
        return components?.url ?? contentURL
    }

    func fragment(for view: WrexhamWidgetView) -> String {
        var items = URLComponents(string: "?\(contentURL.fragment ?? "")")?.queryItems ?? []
        let overrides = [
            URLQueryItem(name: "locale", value: locale),
            URLQueryItem(name: "region", value: region),
            URLQueryItem(name: "view", value: view.rawValue)
        ].filter { $0.value != nil }
        let overriddenNames = Set(overrides.map(\.name))
        items.removeAll { overriddenNames.contains($0.name) }
        items.append(contentsOf: overrides)
        if let scenario {
            items.removeAll { $0.name == "scenario" }
            if !scenario.isEmpty {
                items.append(URLQueryItem(name: "scenario", value: scenario))
            }
        }

        var components = URLComponents()
        components.queryItems = items
        return components.percentEncodedQuery ?? ""
    }
}

/// Proof of concept gating for the Wrexham widget. Only shows in local developer builds, and the content URL can be
/// overridden on the simulator with:
/// `xcrun simctl spawn booted defaults write org.mozilla.ios.Fennec WrexhamWidgetPoC.contentURL "<url>"`
struct WrexhamWidgetPoCSettings {
    static let defaultContentURL = URL(string: "http://localhost:5199/ios.html")!

    private enum Keys {
        static let isHidden = "WrexhamWidgetPoC.isHidden"
        static let contentURL = "WrexhamWidgetPoC.contentURL"
    }

    private let userDefaults: UserDefaultsInterface
    private let buildChannel: AppBuildChannel
    private let locale: Locale

    init(userDefaults: UserDefaultsInterface = UserDefaults.standard,
         buildChannel: AppBuildChannel = AppConstants.buildChannel,
         locale: Locale = .current) {
        self.userDefaults = userDefaults
        self.buildChannel = buildChannel
        self.locale = locale
    }

    var isEnabled: Bool {
        return buildChannel == .developer && !userDefaults.bool(forKey: Keys.isHidden)
    }

    func hide() {
        userDefaults.set(true, forKey: Keys.isHidden)
    }

    private var regionCode: String? {
        if #available(iOS 16, *) {
            return locale.region?.identifier
        }
        return locale.regionCode
    }

    var configuration: WrexhamWidgetConfiguration {
        let overrideURL = userDefaults.string(forKey: Keys.contentURL).flatMap { URL(string: $0) }
        return WrexhamWidgetConfiguration(
            contentURL: overrideURL ?? Self.defaultContentURL,
            locale: locale.identifier.replacingOccurrences(of: "_", with: "-"),
            region: regionCode
        )
    }
}
