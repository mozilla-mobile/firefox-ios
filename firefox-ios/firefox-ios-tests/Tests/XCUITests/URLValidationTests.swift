// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

class URLValidationTests: BaseTestCase {
    let urlTypes = ["www.mozilla.org", "www.mozilla.org/", "https://www.mozilla.org", "www.mozilla.org/en", "www.mozilla.org/en-",
                    "www.mozilla.org/en-US", "https://www.mozilla.org/", "https://www.mozilla.org/en", "https://www.mozilla.org/en-US"]
    let urlHttpTypes = ["http://example.com", "http://example.com/"]
    var browserScreen: BrowserScreen!
    private var toolbarScreen: ToolbarScreen!
    private var settingScreen: SettingScreen!
    private var searchSettingsScreen: SearchSettingsScreen!

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = true
        browserScreen = BrowserScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        settingScreen = SettingScreen(app: app)
        searchSettingsScreen = SearchSettingsScreen(app: app)

        toolbarScreen.openSettingsFromMenu()
        settingScreen.navigateToSearchSettings()
        searchSettingsScreen.tapOnShowSearchSuggestionsSwitch()
        // Skip FirefoxSuggest setting for FirefoxBeta and Firefox
        if isFennec {
            searchSettingsScreen.tapOnSuggestionsFromTheWebSwitch()
        }
        settingScreen.tapBackToSettings()
        settingScreen.closeSettingsWithDoneButton()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2460854
    // Smoketest
    func testDifferentURLTypes() {
        for url in urlTypes {
            browserScreen.navigateToURL(url)
            browserScreen.assertWebViewHasContent()
            browserScreen.assertAddressBarContains(value: "mozilla.org")
            clearURL()
        }

        for url in urlHttpTypes {
            browserScreen.navigateToURL(url)
            browserScreen.assertWebViewHasContent()
            browserScreen.assertAddressBarContains(value: "example.com")
            clearURL()
        }
    }

    private func clearURL() {
        browserScreen.tapOnAddressBar()
        browserScreen.clearURL()
    }
}
