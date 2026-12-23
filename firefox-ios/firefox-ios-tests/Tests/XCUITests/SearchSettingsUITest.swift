// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

let defaultSearchEngine1 = "Google"
let defaultSearchEngine2 = "Bing"
let customSearchEngine = ["name": "youtube", "url": "https://youtube.com/search?q=%s"]

class SearchSettingsUITests: BaseTestCase {
    private var settingScreen: SettingScreen!
    private var toolbarScreen: ToolbarScreen!
    private var mainMenuScreen: MainMenuScreen!
    private var searchSettingsScreen: SearchSettingsScreen!

    override func setUp() async throws {
        try await super.setUp()
        toolbarScreen = ToolbarScreen(app: app)
        mainMenuScreen = MainMenuScreen(app: app)
        settingScreen = SettingScreen(app: app)
        searchSettingsScreen = SearchSettingsScreen(app: app)
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.tapSettings()
        settingScreen.navigateToSearchSettings()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2435664
    // Smoketest
    func testDefaultSearchEngine() {
        // Check the default browser
        searchSettingsScreen.assertDefaultSearchEngine(is: defaultSearchEngine1)

        // Change to another browser and check it is set as default
        searchSettingsScreen.selectDefaultSearchEngine(named: defaultSearchEngine2)
        searchSettingsScreen.assertDefaultSearchEngine(is: defaultSearchEngine2)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2353247
    // Smoketest
    func testCustomSearchEngineIsEditable() {
        // Add a custom search engine and check that it appears on the list
        addCustomSearchEngine()

        // Check that it can be edited
        searchSettingsScreen.assertEditButton(isEnabled: true)
        searchSettingsScreen.tapEditButton()
        searchSettingsScreen.assertDoneButtonIsEnabled()
        searchSettingsScreen.assertDeleteControlExists(forEngine: customSearchEngine["name"]!)
    }

    private func addCustomSearchEngine() {
        searchSettingsScreen.addCustomSearchEngine(title: customSearchEngine["name"]!, url: customSearchEngine["url"]!)
        // Check that custom engine has been added successfully
        searchSettingsScreen.assertSearchEngineExists(named: customSearchEngine["name"]!)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2353248
    // Regression
    func testCustomSearchEngineAsDefaultIsNotEditable() {
        // Edit is disabled
        searchSettingsScreen.assertEditButton(isEnabled: false)

        addCustomSearchEngine()
        // Edit is enabled
        searchSettingsScreen.assertEditButton(isEnabled: true)

        // Select the custom engine as the default one
        searchSettingsScreen.selectDefaultSearchEngine(named: customSearchEngine["name"]!)
        // Edit is disabled
        searchSettingsScreen.assertEditButton(isEnabled: false)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2353249
    func testNavigateToSearchPickerTurnsOffEditing() {
        // Edit is disabled
        searchSettingsScreen.assertEditButton(isEnabled: false)

        addCustomSearchEngine()
        // Edit is enabled
        searchSettingsScreen.assertEditButton(isEnabled: true)
        searchSettingsScreen.tapEditButton()
        searchSettingsScreen.assertDoneButtonIsEnabled()

        // Navigate to the search engine picker and back
        searchSettingsScreen.openAndCancelDefaultSearchEnginePicker()

        // Check to see we're not in editing state, edit is enable and done does not appear
        searchSettingsScreen.assertEditButton(isEnabled: true)
        searchSettingsScreen.assertDoneButtonDoesNotExist()

        // Make sure switches are there. Firefox Suggest is turned off on Firefox, so only Fennec has its row
        searchSettingsScreen.assertAllRowsHaveSwitches(
            except: isFennec ? [.defaultEngine, .addEngine, .suggestLearnMore] : [.defaultEngine, .addEngine]
        )
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2353250
    // Regression
    func testDeletingLastCustomEngineExitsEditing() {
        // Edit is disabled
        searchSettingsScreen.assertEditButton(isEnabled: false)
        // Add a custom search engine
        addCustomSearchEngine()
        searchSettingsScreen.assertEditButton(isEnabled: true)
        // Remove the custom search engine and check that edit is disabled
        searchSettingsScreen.deleteCustomSearchEngine(named: customSearchEngine["name"]!)
        searchSettingsScreen.assertEditButton(isEnabled: false)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4146325
    // Regression
    func testGoogleLensToggleHiddenWhenGoogleIsAlternativeEngine() {
        // Positive control: with Google as the default engine, the Google Lens toggle is shown
        searchSettingsScreen.assertGoogleLensToggleExists()

        // Step 1: Bing becomes the default engine and Google stays enabled as an alternative
        searchSettingsScreen.selectDefaultSearchEngine(named: defaultSearchEngine2)
        searchSettingsScreen.assertDefaultSearchEngine(is: defaultSearchEngine2)
        searchSettingsScreen.assertAlternativeSearchEngineIsEnabled(named: defaultSearchEngine1)

        // Step 2: reopening Settings > Search, the Google Lens toggle is not shown
        searchSettingsScreen.tapOnBackButton()
        settingScreen.navigateToSearchSettings()
        searchSettingsScreen.assertGoogleLensToggleDoesNotExist()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4146322
    // Regression
    func testGoogleLensToggleVisibleWhenGoogleIsDefaultEngine() {
        // Step 1: Google is the default search engine
        searchSettingsScreen.assertDefaultSearchEngine(is: defaultSearchEngine1)

        // Step 2: Settings > Search shows the Google Lens toggle with its description
        searchSettingsScreen.assertGoogleLensToggleIsDisplayedWithDescription()
    }
}

class SearchSettingsSuggestUITests: BaseTestCase {
    private let nonSponsoredSearchTerm = "fifa"
    private let nonSponsoredSuggestionTitlePrefix = "Wikipedia - FIFA"
    private let localSitesSearchTerm = "localhost"
    // History is offered as one row per visited origin rather than per page, so the row is titled
    // with the origin. Bookmarks are matched separately and do keep their page title
    private let visitedOriginRowTitle = "localhost:\(serverPort)/"
    private let bookmarkedPageTitle = TestLabels.exampleDomain

    private var toolbarScreen: ToolbarScreen!
    private var mainMenuScreen: MainMenuScreen!
    private var settingScreen: SettingScreen!
    private var searchSettingsScreen: SearchSettingsScreen!
    private var browserScreen: BrowserScreen!
    private var tabTrayScreen: TabTrayScreen!

    override func setUp() async throws {
        try await super.setUp()
        toolbarScreen = ToolbarScreen(app: app)
        mainMenuScreen = MainMenuScreen(app: app)
        settingScreen = SettingScreen(app: app)
        searchSettingsScreen = SearchSettingsScreen(app: app)
        browserScreen = BrowserScreen(app: app)
        tabTrayScreen = TabTrayScreen(app: app)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753086
    // Regression
    func testSearchSettingsMenuUIWithFirefoxSuggestEnabled() {
        enrollInFirefoxSuggestRollout(ingestingSuggestions: false)

        openSearchSettings()

        searchSettingsScreen.assertDefaultSearchEngineSectionExists()
        searchSettingsScreen.assertAlternativeSearchEnginesSectionExists()
        searchSettingsScreen.assertAddSearchEngineRowExists()
        searchSettingsScreen.assertShowSearchSuggestionsSwitchIsOn()
        searchSettingsScreen.assertShowInPrivateSessionsSwitchIsOff()
        searchSettingsScreen.assertSearchBrowsingHistorySwitchIsOn()
        searchSettingsScreen.assertSearchBookmarksSwitchIsOn()
        searchSettingsScreen.assertSearchSyncedTabsSwitchIsOn()
        searchSettingsScreen.assertSuggestionsFromTheWebSwitchIsOn()
        searchSettingsScreen.assertSuggestionsFromSponsorsSwitchIsOn()
        searchSettingsScreen.assertLearnMoreAboutFirefoxSuggestRowExists()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753072
    // Regression
    func testSponsoredSuggestionsToggle() {
        enrollInFirefoxSuggestRollout()

        // Step 1: the toggle is displayed with its title and description
        openSearchSettings()
        searchSettingsScreen.assertSuggestionsFromSponsorsSwitchIsDisplayed()

        // Step 2: it is ON by default and can be switched both ways
        searchSettingsScreen.assertSuggestionsFromSponsorsSwitchIsOn()
        searchSettingsScreen.tapOnSuggestionsFromSponsorsSwitch()
        searchSettingsScreen.assertSuggestionsFromSponsorsSwitchIsOff()
        searchSettingsScreen.tapOnSuggestionsFromSponsorsSwitch()
        searchSettingsScreen.assertSuggestionsFromSponsorsSwitchIsOn()

        // Bug: sponsored suggestions may not show up on iPad
        // https://github.com/mozilla-mobile/firefox-ios/issues/35243
        guard !iPad() else { return }

        // Step 3: with the toggle ON, a sponsored suggestion is offered
        openNewTabFromSearchSettings()
        browserScreen.searchAndAssertSuggestResult(
            term: SponsoredSuggestKeyword,
            titlePrefix: SponsoredSuggestTitlePrefix,
            kind: .sponsored
        )

        // Step 4: with the toggle OFF, it is not
        browserScreen.dismissURLBarOverlay()
        openSearchSettings()
        searchSettingsScreen.tapOnSuggestionsFromSponsorsSwitch()
        searchSettingsScreen.assertSuggestionsFromSponsorsSwitchIsOff()
        openNewTabFromSearchSettings()
        browserScreen.searchFromAddressBar(term: SponsoredSuggestKeyword)
        // The Suggest section must still render, otherwise the sponsored entry could be missing
        // simply because no suggestions came back at all
        browserScreen.assertSuggestResult(
            titlePrefix: SponsoredSuggestTitlePrefix,
            kind: .sponsored,
            shouldExist: false,
            suggestSectionExists: true
        )
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753071
    // Regression
    func testNonSponsoredSuggestionsToggle() {
        enrollInFirefoxSuggestRollout()

        // Step 1: the toggle is displayed with its title and description
        openSearchSettings()
        searchSettingsScreen.assertSuggestionsFromTheWebSwitchIsDisplayed()

        // Step 2: it is ON by default and can be switched both ways
        searchSettingsScreen.assertSuggestionsFromTheWebSwitchIsOn()
        searchSettingsScreen.tapOnSuggestionsFromTheWebSwitch()
        searchSettingsScreen.assertSuggestionsFromTheWebSwitchIsOff()
        searchSettingsScreen.tapOnSuggestionsFromTheWebSwitch()
        searchSettingsScreen.assertSuggestionsFromTheWebSwitchIsOn()

        // Bug: the sponsored suggestion used below as a control may not show up on iPad
        // https://github.com/mozilla-mobile/firefox-ios/issues/35243
        guard !iPad() else { return }

        // Step 3: with the toggle ON, a non-sponsored suggestion is offered
        openNewTabFromSearchSettings()
        browserScreen.searchAndAssertSuggestResult(
            term: nonSponsoredSearchTerm,
            titlePrefix: nonSponsoredSuggestionTitlePrefix,
            kind: .nonSponsored
        )

        // Step 4: with the toggle OFF, it is not
        browserScreen.dismissURLBarOverlay()
        openSearchSettings()
        searchSettingsScreen.tapOnSuggestionsFromTheWebSwitch()
        searchSettingsScreen.assertSuggestionsFromTheWebSwitchIsOff()
        openNewTabFromSearchSettings()
        // Sponsored suggestions are left on as the control: they prove suggestions are still being
        // served, so the missing web entry cannot be an empty Suggest response
        browserScreen.searchAndAssertSuggestResult(
            term: SponsoredSuggestKeyword,
            titlePrefix: SponsoredSuggestTitlePrefix,
            kind: .sponsored
        )
        browserScreen.searchFromAddressBar(term: nonSponsoredSearchTerm)
        browserScreen.assertSuggestResult(
            titlePrefix: nonSponsoredSuggestionTitlePrefix,
            kind: .nonSponsored,
            shouldExist: false,
            suggestSectionExists: true
        )
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753068
    // Regression
    func testBrowsingHistorySuggestionsToggle() {
        seedHistoryAndBookmark()

        // Step 1: the toggle is displayed
        openSearchSettings()
        searchSettingsScreen.assertSearchBrowsingHistorySwitchIsDisplayed()

        // Step 2: it is ON by default and can be switched both ways
        searchSettingsScreen.assertSearchBrowsingHistorySwitchIsOn()
        searchSettingsScreen.tapOnSearchBrowsingHistorySwitch()
        searchSettingsScreen.assertSearchBrowsingHistorySwitchIsOff()
        searchSettingsScreen.tapOnSearchBrowsingHistorySwitch()
        searchSettingsScreen.assertSearchBrowsingHistorySwitchIsOn()

        // Step 3: with the toggle ON, the visited page is suggested
        openNewTabFromSearchSettings()
        browserScreen.searchFromAddressBar(term: localSitesSearchTerm)
        browserScreen.assertSuggestionRow(titled: visitedOriginRowTitle)
        browserScreen.assertSuggestionRow(titled: bookmarkedPageTitle)

        // Step 4: with the toggle OFF, it is not
        browserScreen.dismissURLBarOverlay()
        openSearchSettings()
        searchSettingsScreen.tapOnSearchBrowsingHistorySwitch()
        searchSettingsScreen.assertSearchBrowsingHistorySwitchIsOff()
        openNewTabFromSearchSettings()
        browserScreen.searchFromAddressBar(term: localSitesSearchTerm)
        // The bookmark row is the control: it comes from the same awesomebar query, so its presence
        // proves the history row is filtered out rather than simply not looked up yet
        browserScreen.assertSuggestionRow(titled: bookmarkedPageTitle)
        browserScreen.assertSuggestionRow(titled: visitedOriginRowTitle, shouldExist: false)
    }

    /// Leaves one page in browsing history and another bookmarked, with no tab open for either, so
    /// that each row in the address bar can only come from the source being asserted on.
    private func seedHistoryAndBookmark() {
        browserScreen.openURL(path(forTestPage: TestPages.mozillaBook))
        waitUntilPageLoad()

        toolbarScreen.openNewTabFromTabTray()
        browserScreen.openTypedURL(path(forTestPage: TestPages.exampleHTML))
        waitUntilPageLoad()
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.tapBookmarkPage()

        toolbarScreen.openTabTray()
        tabTrayScreen.closeAllTabs()
    }

    private func openSearchSettings() {
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.tapSettings()
        settingScreen.navigateToSearchSettings()
        searchSettingsScreen.assertNavBarVisible()
    }

    private func openNewTabFromSearchSettings() {
        searchSettingsScreen.tapOnBackButton()
        settingScreen.closeSettingsWithDoneButton()
        toolbarScreen.openNewTabFromTabTray()
    }
}
