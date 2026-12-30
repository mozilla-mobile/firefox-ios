// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

public enum LaunchArguments {
    public static let Test = "FIREFOX_TEST"
    public static let PerformanceTest = "FIREFOX_PERFORMANCE_TEST"
    public static let SkipIntro = "FIREFOX_SKIP_INTRO"
    public static let SkipWhatsNew = "FIREFOX_SKIP_WHATS_NEW"
    public static let SkipETPCoverSheet = "FIREFOX_SKIP_ETP_COVER_SHEET"
    public static let SkipContextualHints = "FIREFOX_SKIP_CONTEXTUAL_HINTS"
    public static let SkipSponsoredShortcuts = "FIREFOX_SKIP_SPONSORED_SHORTCUTS"
    public static let SkipTermsOfUse = "FIREFOX_SKIP_TERMS_OF_USE"
    public static let ClearProfile = "FIREFOX_CLEAR_PROFILE"
    /// Re-enables tab session restore, which `Test` otherwise skips to give every UI test a clean
    /// tab state. Only needed by tests that relaunch the app and assert on the restored tabs.
    public static let EnableSessionRestore = "FIREFOX_ENABLE_SESSION_RESTORE"
    /// Re-enables the Start at Home feature, which `Test` otherwise always skips. Only needed by
    /// tests that assert on the Opening screen setting.
    public static let EnableStartAtHome = "FIREFOX_ENABLE_START_AT_HOME"
    /// Clears the WKWebView website data store (cookies, local storage, cache) on launch. Web data
    /// lives in WKWebsiteDataStore, which ClearProfile does not touch.
    public static let ClearWebData = "FIREFOX_CLEAR_WEB_DATA"
    public static let StageServer = "FIREFOX_USE_STAGE_SERVER"
    public static let FxAChinaServer = "FIREFOX_USE_FXA_CHINA_SERVER"
    public static let DeviceName = "DEVICE_NAME"
    public static let ServerPort = "GCDWEBSERVER_PORT:"
    /// Endpoint Glean uploads pings to while running UI tests, e.g.
    /// `GLEAN_TEST_SERVER_ENDPOINT:http://localhost:8080`. Without it, UI test pings never leave the device.
    public static let GleanTestServerEndpoint = "GLEAN_TEST_SERVER_ENDPOINT:"
    public static let SkipAddingGoogleTopSite = "SKIP_ADDING_GOOGLE_TOP_SITE"
    public static let SkipDefaultBrowserOnboarding = "SKIP_DEFAULT_BROWSER_ONBOARDING"
    /// Forces the "is default browser" state to false and prevents the iOS 18.2+ system API from
    /// re-querying it at launch, so the default-browser onboarding card renders deterministically.
    public static let ResetDefaultBrowserStatus = "RESET_DEFAULT_BROWSER_STATUS"
    public static let LoadExperiment = "LOAD_EXPERIMENT"
    public static let ExperimentFeatureName = "EXPERIMENT_FEATURE_NAME"
    public static let DisableAnimations = "DISABLE_ANIMATIONS"
    public static let ResetMicrosurveyExpirationCount = "RESET_MICROSURVEY_EXPIRATION_COUNT"
    public static let SkipAppleIntelligence = "SKIP_APPLE_INTELLIGENCE"

    // After the colon, put the name of the file to load from test bundle
    public static let LoadDatabasePrefix = "FIREFOX_LOAD_DB_NAMED:"
    public static let LoadTabsStateArchive = "LOAD_TABS_STATE_ARCHIVE_NAMED:"

    // MARK: iOS Installations
    /// Clears the installation history kept in the keychain and marks the installation as unprocessed, so the launch counts
    /// as a first install (NOTE: The keychain survives `ClearProfile` and app reinstalls)
    public static let ResetInstallationHistory = "FIREFOX_RESET_INSTALLATION_HISTORY"
    /// Keeps the installation history in the keychain but marks the installation as unprocessed, so the launch counts as a
    /// reinstall on this device and increments the install counter.
    public static let SimulateReinstall = "FIREFOX_SIMULATE_REINSTALL"

    /// After the colon, put a URL to route once startup finishes, as if the app had been opened with it
    /// (an internal scheme deep link such as `fennec://deep-link?url=settings/theme`).
    /// For web pages, use `fennec://open-url?url=<encoded url>`: a bare http(s) URL is handled as Firefox being
    /// opened as the default browser, which marks it as the default browser and records telemetry.
    /// Repeat the argument to route several URLs in order.
    public static let OpenURL = "FIREFOX_OPEN_URL:"

    /// The URLs passed with `OpenURL` in `arguments`, in order. Arguments that aren't valid URLs are skipped.
    public static func openURLs(in arguments: [String]) -> [URL] {
        return arguments.compactMap { argument in
            guard argument.hasPrefix(OpenURL) else { return nil }
            let value = String(argument.dropFirst(OpenURL.count))
            guard let url = URL(string: value), url.scheme != nil else { return nil }
            return url
        }
    }
}
