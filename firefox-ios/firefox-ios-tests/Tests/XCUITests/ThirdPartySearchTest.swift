// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

class ThirdPartySearchTest: BaseTestCase {
    private let customEngineName = "Mozilla Engine"
    private let customEngineURL = "https://developer.mozilla.org/search?q=%s"

    private var browserScreen: BrowserScreen!
    private var toolbarScreen: ToolbarScreen!
    private var settingScreen: SettingScreen!
    private var searchSettingsScreen: SearchSettingsScreen!
    private var searchScreen: SearchScreen!

    override func setUp() async throws {
        // The engine is verified through the host shown in the address bar
        launchArguments += [
            "\(LaunchArguments.LoadExperiment)searchTermInAddressBarOff",
            "\(LaunchArguments.ExperimentFeatureName)toolbar-refactor-feature"
        ]
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        settingScreen = SettingScreen(app: app)
        searchSettingsScreen = SearchSettingsScreen(app: app)
        searchScreen = SearchScreen(app: app)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2443998
    // Regression
    func testCustomSearchEngines() {
        addCustomSearchEngine()
        closeSearchSettings()

        // Perform a search using a custom search engine
        browserScreen.searchFromAddressBar(term: "window")
        searchScreen.tapSearchEngineButton(named: customEngineName)
        waitUntilPageLoad()

        // The search should be performed on MDN and not on the default engine
        browserScreen.assertAddressBarValueEquals("developer.mozilla.org")
        browserScreen.assertWebViewShowsText(containing: "MDN")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2444328
    // Regression
    func testCustomSearchEngineAsDefault() {
        addCustomSearchEngine()

        // Go to settings and set MDN as the default
        searchSettingsScreen.selectDefaultSearchEngine(named: customEngineName)
        closeSearchSettings()

        // Perform a search to check
        browserScreen.searchFromAddressBar(term: "window")
        browserScreen.typeOnSearchBar(text: "\n")
        waitUntilPageLoad()

        // Ensure that the default search is MDN
        browserScreen.assertAddressBarValueEquals("developer.mozilla.org")
        browserScreen.assertWebViewShowsText(containing: "MDN")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306941
    // Regression
    func testCustomSearchEngineDeletion() {
        addCustomSearchEngine()
        closeSearchSettings()

        // Search with the added engine
        browserScreen.searchFromAddressBar(term: "window")
        searchScreen.tapSearchEngineButton(named: customEngineName)
        waitUntilPageLoad()
        browserScreen.assertAddressBarValueEquals("developer.mozilla.org")

        // Make the added engine the default and search with Go
        openSearchSettings()
        searchSettingsScreen.selectDefaultSearchEngine(named: customEngineName)
        searchSettingsScreen.assertDefaultSearchEngine(is: customEngineName)
        closeSearchSettings()
        browserScreen.searchFromAddressBar(term: "window")
        browserScreen.typeOnSearchBar(text: "\n")
        waitUntilPageLoad()
        browserScreen.assertAddressBarValueEquals("developer.mozilla.org")

        // Search with another listed engine
        browserScreen.searchFromAddressBar(term: "window")
        searchScreen.tapSearchEngineButton(named: defaultSearchEngine2)
        waitUntilPageLoad()
        browserScreen.assertAddressBarValueEquals("bing.com")

        // The default engine can't be deleted, so restore Google as the default first
        openSearchSettings()
        searchSettingsScreen.selectDefaultSearchEngine(named: defaultSearchEngine1)
        searchSettingsScreen.assertDefaultSearchEngine(is: defaultSearchEngine1)
        searchSettingsScreen.deleteCustomSearchEngine(named: customEngineName)
        closeSearchSettings()

        // Perform a search to check
        browserScreen.searchFromAddressBar(term: "window")
        searchScreen.assertSearchTableVisible()
        searchScreen.assertSearchEngineButtonDoesNotExist(named: customEngineName)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2444333
    func testCustomEngineFromIncorrectTemplate() {
        openSearchSettings()
        searchSettingsScreen.openAddSearchEngine()
        searchSettingsScreen.typeCustomEngineTitle("Feeling Lucky")
        searchSettingsScreen.pasteCustomEngineURL("http://www.google.com/search?q=&btnI")
        searchSettingsScreen.tapSaveCustomEngine()

        // The alert appears on iOS 15 but it disappears by itself immediately.
        if #available(iOS 16, *) {
            searchSettingsScreen.assertCustomEngineFormErrorAlertShown()
        }
    }

    private func openSearchSettings() {
        toolbarScreen.openSettingsFromMenu()
        settingScreen.navigateToSearchSettings()
    }

    private func addCustomSearchEngine() {
        openSearchSettings()
        searchSettingsScreen.addCustomSearchEngine(title: customEngineName, url: customEngineURL)
    }

    private func closeSearchSettings() {
        searchSettingsScreen.tapOnBackButton()
        settingScreen.closeSettingsWithDoneButton()
    }
}
