// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common

@testable import Client

final class WrexhamWidgetConfigurationTests: XCTestCase {
    func test_url_addsLocaleRegionAndView() {
        let url = makeConfiguration("https://widgets.example.com/ios.html").url(for: .table)
        XCTAssertEqual(url.absoluteString, "https://widgets.example.com/ios.html#locale=en-GB&region=GB&view=table")
    }

    func test_url_keepsExistingFragmentItemsAndOverridesHostOnes() {
        let url = makeConfiguration("https://widgets.example.com/ios.html#scenario=live&view=fixtures").url(for: .matches)
        XCTAssertEqual(url.absoluteString,
                       "https://widgets.example.com/ios.html#scenario=live&locale=en-GB&region=GB&view=matches")
    }

    func test_url_omitsRegionWhenUnknown() {
        let configuration = WrexhamWidgetConfiguration(contentURL: URL(string: "https://widgets.example.com/ios.html")!,
                                                       locale: "en",
                                                       region: nil)
        XCTAssertEqual(configuration.fragment(for: .matches), "locale=en&view=matches")
    }

    func test_url_scenarioReplacesTheContentURLOne() {
        var configuration = makeConfiguration("https://widgets.example.com/ios.html#scenario=live")
        configuration.scenario = "penalties"
        XCTAssertEqual(configuration.fragment(for: .matches), "locale=en-GB&region=GB&view=matches&scenario=penalties")
        XCTAssertEqual(configuration.activeScenario, "penalties")
    }

    func test_url_emptyScenarioRemovesTheContentURLOne() {
        var configuration = makeConfiguration("https://widgets.example.com/ios.html#scenario=live")
        configuration.scenario = ""
        XCTAssertEqual(configuration.fragment(for: .matches), "locale=en-GB&region=GB&view=matches")
        XCTAssertEqual(configuration.activeScenario, "")
    }

    func test_activeScenario_fallsBackToTheContentURL() {
        XCTAssertEqual(makeConfiguration("https://widgets.example.com/ios.html#scenario=live").activeScenario, "live")
        XCTAssertEqual(makeConfiguration("https://widgets.example.com/ios.html").activeScenario, "")
    }

    func test_pocSettings_enabledOnlyOnDeveloperBuildsUntilHidden() {
        let userDefaults = MockUserDefaults()
        XCTAssertFalse(WrexhamWidgetPoCSettings(userDefaults: userDefaults, buildChannel: .beta).isEnabled)

        let settings = WrexhamWidgetPoCSettings(userDefaults: userDefaults, buildChannel: .developer)
        XCTAssertTrue(settings.isEnabled)

        settings.hide()
        XCTAssertFalse(settings.isEnabled)
    }

    func test_pocSettings_usesContentURLOverride() {
        let userDefaults = MockUserDefaults()
        userDefaults.set("https://widgets.example.com/ios.html", forKey: "WrexhamWidgetPoC.contentURL")
        let settings = WrexhamWidgetPoCSettings(userDefaults: userDefaults,
                                                buildChannel: .developer,
                                                locale: Locale(identifier: "en_GB"))
        XCTAssertEqual(settings.configuration.contentURL.absoluteString, "https://widgets.example.com/ios.html")
        XCTAssertEqual(settings.configuration.locale, "en-GB")
        XCTAssertEqual(settings.configuration.region, "GB")
    }

    func test_isOrigin_matchesSchemeHostAndPort() {
        let configuration = makeConfiguration("http://localhost:5199/ios.html")
        XCTAssertTrue(configuration.isOrigin(scheme: "http", host: "localhost", port: 5199))
        XCTAssertFalse(configuration.isOrigin(scheme: "http", host: "localhost", port: 5999))
        XCTAssertFalse(configuration.isOrigin(scheme: "https", host: "localhost", port: 5199))
        XCTAssertFalse(configuration.isOrigin(scheme: "http", host: "example.com", port: 5199))
    }

    func test_isOrigin_usesZeroForTheDefaultPort() {
        let configuration = makeConfiguration("https://widgets.example.com/ios.html")
        XCTAssertTrue(configuration.isOrigin(scheme: "https", host: "widgets.example.com", port: 0))
        XCTAssertFalse(configuration.isOrigin(scheme: "https", host: "widgets.example.com", port: 443))
    }

    private func makeConfiguration(_ string: String) -> WrexhamWidgetConfiguration {
        return WrexhamWidgetConfiguration(contentURL: URL(string: string)!, locale: "en-GB", region: "GB")
    }
}
