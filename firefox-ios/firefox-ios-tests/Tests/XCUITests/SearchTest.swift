// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common

private let LabelPrompt = "Turn on search suggestions?"
private let SuggestedSite = "foobar meaning"
private let SuggestedSite2 = "foobar google"
private let SuggestedSite3 = "foobar"

private let SuggestedSite4 = "foobar buffer length"
private let SuggestedSite5 = "foobar burn cd"
private let SuggestedSite6 = "foobar/ b"

class SearchTests: FeatureFlaggedTestBase {
    var toolbarScreen: ToolbarScreen!
    var browserScreen: BrowserScreen!
    var firefoxHomePageScreen: FirefoxHomePageScreen!
    var searchScreen: SearchScreen!
    var searchSettingsScreen: SearchSettingsScreen!
    var settingsScreen: SettingScreen!
    var tabTrayScreen: TabTrayScreen!
    var topSitesScreen: TopSitesScreen!

    override func setUp() async throws {
        try await super.setUp()
        toolbarScreen = ToolbarScreen(app: app)
        browserScreen = BrowserScreen(app: app)
        settingsScreen = SettingScreen(app: app)
        searchSettingsScreen = SearchSettingsScreen(app: app)
        searchScreen = SearchScreen(app: app)
        tabTrayScreen = TabTrayScreen(app: app)
        topSitesScreen = TopSitesScreen(app: app)
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
        try await super.tearDown()
    }

    private func typeOnSearchBar(text: String) {
        browserScreen.tapOnAddressBar()
        browserScreen.tapClearButtonIfExists()
        browserScreen.getAddressBarElement().tapAndTypeText(text)
    }

    private func enterTextOnSearchBar(text: String) {
        browserScreen.tapOnAddressBar()
        browserScreen.typeOnSearchBar(text: text)
        browserScreen.typeOnSearchBar(text: "\r")
    }

    private func suggestionsOnOff() {
        navigator.goto(SearchSettings)
        app.tables.switches["Show Search Suggestions"].waitAndTap()
        app.navigationBars["Search"].buttons["Settings"].waitAndTap()
        app.navigationBars["Settings"].buttons[AccessibilityIdentifiers.Settings.navigationBarItem].waitAndTap()
    }

    private func validateSearchSuggestionText(typeText: String) {
        // Open a new tab and start typing "text"
        navigator.createNewTab()
        typeOnSearchBar(text: typeText)

        // In the search suggestion, "text" should be displayed
        let predicate = NSPredicate(format: "label CONTAINS[c] %@", "localhost")
        let elementQuery = app.staticTexts.containing(predicate)
        mozWaitForElementToExist(elementQuery.element)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2436093
    // Regression
    func testPromptPresence() {
        // Suggestion is on by default (starting on Oct 24th 2017), so the prompt should not appear
        app.launch()
        typeOnSearchBar(text: "foobar")
        mozWaitForElementToNotExist(app.staticTexts[LabelPrompt])

        // Suggestions should be shown
        mozWaitForElementToExist(app.tables["SiteTable"].cells.firstMatch)

        // Disable Search suggestion
        app.buttons[AccessibilityIdentifiers.Browser.UrlBar.cancelButton].waitAndTap()

        waitForTabsButton()
        app.buttons[AccessibilityIdentifiers.Toolbar.settingsMenuButton].waitAndTap()
        navigator.nowAt(BrowserTabMenu)
        suggestionsOnOff()

        // Suggestions should not be shown
        mozWaitForElementToNotExist(app.tables["SiteTable"].cells.firstMatch)
        typeOnSearchBar(text: "foobar")
        mozWaitForElementToNotExist(app.tables["SiteTable"].cells.firstMatch)

        // Verify that previous choice is remembered
        app.buttons[AccessibilityIdentifiers.Browser.UrlBar.cancelButton].waitAndTap()
        navigator.nowAt(HomePanelsScreen)
        waitForTabsButton()

        typeOnSearchBar(text: "foobar")
        mozWaitForElementToNotExist(app.tables["SiteTable"].cells[SuggestedSite])

        app.buttons[AccessibilityIdentifiers.Browser.UrlBar.cancelButton].waitAndTap()
        waitForTabsButton()
        app.buttons[AccessibilityIdentifiers.Toolbar.settingsMenuButton].waitAndTap()
        navigator.nowAt(BrowserTabMenu)

        // Reset suggestion button, set it to on
        suggestionsOnOff()
        navigator.nowAt(HomePanelsScreen)
        waitForTabsButton()

        // Suggestions prompt should appear
        typeOnSearchBar(text: "foobar")
        mozWaitForElementToExist(app.tables["SiteTable"].cells.firstMatch)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2436094
    func testDoNotShowSuggestionsWhenEnteringURL() {
        app.launch()
        // According to bug 1192155 if a string contains /, do not show suggestions, if there a space an a string,
        // the suggestions are shown again
        typeOnSearchBar(text: "foobar")
        mozWaitForElementToNotExist(app.staticTexts[LabelPrompt])

        // Suggestions should be shown
        mozWaitForElementToExist(app.tables["SiteTable"])
        if !(app.tables["SiteTable"].cells.staticTexts[SuggestedSite].exists) {
            if !(app.tables["SiteTable"].cells.staticTexts[SuggestedSite2].exists) {
                mozWaitForElementToExist(
                    app.tables["SiteTable"].cells.staticTexts[SuggestedSite3]
                )
            }
        }

        // Typing / should stop showing suggestions
        urlBarAddress.typeText("/")
        mozWaitForElementToNotExist(app.tables["SiteTable"].cells[SuggestedSite])

        // Typing space and char after / should show suggestions again
        urlBarAddress.typeText(" b")
        mozWaitForElementToExist(app.tables["SiteTable"])
        if !(app.tables["SiteTable"].cells.staticTexts[SuggestedSite4].exists) {
            if !(app.tables["SiteTable"].cells.staticTexts[SuggestedSite5].exists) {
                if #available(iOS 16, *) {
                    mozWaitForElementToExist(app.tables["SiteTable"].cells.staticTexts[SuggestedSite6])
                }
            }
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2436095
    func testCopyPasteComplete() {
        // Copy, Paste and Go to url
        app.launch()
        typeOnSearchBar(text: "www.mozilla.org")
        if iPad() {
            urlBarAddress.waitAndTap()
            urlBarAddress.waitAndTap()
        } else {
            urlBarAddress.press(forDuration: 1)
        }
        if !app.menuItems["Select All"].mozWaitForElementToExist(timeout: 3, failOnTimeout: false) {
            if iPad() {
                urlBarAddress.waitAndTap()
            } else {
                urlBarAddress.press(forDuration: 1)
            }
        }
        app.menuItems["Select All"].waitAndTap()
        app.menuItems["Copy"].waitAndTap()
        app.buttons[AccessibilityIdentifiers.Browser.UrlBar.cancelButton].waitAndTap()

        navigator.nowAt(HomePanelsScreen)
        mozWaitForElementToExist(
            app.collectionViews.links[AccessibilityIdentifiers.FirefoxHomepage.TopSites.itemCell]
        )
        navigator.goto(URLBarOpen)

        if !iPad() {
            urlBarAddress.waitAndTap()
        }
        app.menuItems["Paste"].waitAndTap()

        // Verify that the Paste shows the search controller with prompt
        mozWaitForElementToNotExist(app.staticTexts[LabelPrompt])
        app.typeText("\r")
        waitUntilPageLoad()

        // Check that the website is loaded
        let url = app.textFields[AccessibilityIdentifiers.Browser.AddressToolbar.searchTextField]
        mozWaitForValueContains(url, value: "mozilla.org")
        waitUntilPageLoad()

        // Go back, write part of moz, check the autocompletion
        app.buttons[AccessibilityIdentifiers.Toolbar.backButton].waitAndTap()
        waitForTabsButton()
        typeOnSearchBar(text: "moz")
        mozWaitForValueContains(urlBarAddress, value: "moz")
        let value = urlBarAddress.value
        XCTAssertEqual(value as? String, "mozilla.org")
    }

    private func changeSearchEngine(searchEngine: String) {
        let toolbarScreen = ToolbarScreen(app: app)
        let browserScreen = BrowserScreen(app: app)
        let searchSettingsScreen = SearchSettingsScreen(app: app)

        toolbarScreen.assertSettingsButtonExists(timeout: TIMEOUT)
        // issue 28625: iOS 15 may not open the menu fully.
        if #unavailable(iOS 16) {
            navigator.goto(BrowserTabMenu)
            app.swipeUp()
        }
        navigator.goto(SettingsScreen)
        navigator.goto(SearchSettings)
        // Open the list of default search engines and select the desired
        app.tables.cells.element(boundBy: 0).waitAndTap()
        let tablesQuery2 = app.tables
        tablesQuery2.staticTexts.elementContainingText(searchEngine).waitAndTap()

        searchSettingsScreen.waitForSearchEngineSelectionComplete()

        navigator.goto(URLBarOpen)
        navigator.openURL("foo bar")
        browserScreen.addressToolbarContainValue(value: searchEngine.lowercased())
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306940
    // Smoketest
    func testSearchEngine() {
        // The engine is verified through the host shown in the address bar, so keep the search term
        // from replacing the URL there regardless of the channel default for this flag.
        addLaunchArgument(jsonFileName: "searchTermInAddressBarOff", featureName: "toolbar-refactor-feature")
        app.launch()
        navigator.nowAt(NewTabScreen)
        // Change to the each search engine and verify the search uses it
        changeSearchEngine(searchEngine: "Bing")
        changeSearchEngine(searchEngine: "DuckDuckGo")
        changeSearchEngine(searchEngine: "Google")
        changeSearchEngine(searchEngine: "Perplexity")
        changeSearchEngine(searchEngine: "Wikipedia")
        changeSearchEngine(searchEngine: "eBay")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2436091
    // Regression
    func testSearchWithFirefoxOption() {
        // The engine is verified through the host shown in the address bar
        addLaunchArgument(jsonFileName: "searchTermInAddressBarOff", featureName: "toolbar-refactor-feature")
        app.launch()
        navigator.nowAt(BrowserTab)
        navigator.openURL(path(forTestPage: TestPages.mozillaBook))
        waitUntilPageLoad()
        // Select some text and long press to find the option
        browserScreen.longPressWebPageText(containing: "from", duration: 1)
        // Click on the > button to get to that option only on iPhone
        if #available(iOS 26, *) {
            var nextPageLabel = "Forward"
            if #available(iOS 27, *) {
                nextPageLabel = "Next Page"
            }
            while !app.collectionViews.buttons["Search with Firefox"].exists {
                app.buttons[nextPageLabel].firstMatch.waitAndTap()
                waitForElementsToExist(
                    [
                        app.collectionViews.buttons.firstMatch
                    ]
                )
            }
        } else if #available(iOS 16, *) {
            while !app.collectionViews.menuItems["Search with Firefox"].exists {
                app.buttons["Forward"].firstMatch.waitAndTap()
                waitForElementsToExist(
                    [
                        app.collectionViews.menuItems.firstMatch,
                        app.buttons["Forward"]
                    ]
                )
            }
        } else {
            while !app.menuItems["Search with Firefox"].exists {
                app.menuItems["Show more items"].firstMatch.waitAndTap()
                waitForElementsToExist(
                    [
                        app.menuItems.firstMatch,
                        app.menuItems["Show more items"]
                    ]
                )
            }
        }
        if #available(iOS 26, *) {
            app.buttons["Search with Firefox"].waitAndTap()
        } else {
            app.menuItems["Search with Firefox"].waitAndTap()
        }
        waitUntilPageLoad()
        let url = app.textFields[AccessibilityIdentifiers.Browser.AddressToolbar.searchTextField]
        mozWaitForValueContains(url, value: "google")
        // Now there should be two tabs open
        let numTab = app.buttons[AccessibilityIdentifiers.Toolbar.tabsButton].value as? String
        XCTAssertEqual("2", numTab)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2436092
    // Smoketest
    func testSearchAfterTypingTwoWords() {
        let searchTerm = "foo bar"
        // With the flag on, the address bar shows the search term instead of the URL once the
        // results page of the search engine has loaded.
        addLaunchArgument(jsonFileName: "searchTermInAddressBarOn", featureName: "toolbar-refactor-feature")
        app.launch()
        browserScreen.searchFromAddressBar(term: searchTerm)
        browserScreen.assertAddressBarValueEquals(searchTerm, timeout: TIMEOUT_PICKER_PROBE)
        browserScreen.typeOnSearchBar(text: XCUIKeyboardKey.return.rawValue)
        browserScreen.assertAddressBarLeftEditMode()
        waitUntilPageLoad()
        browserScreen.assertAddressBarContains(value: searchTerm)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306943
    // Smoketest
    func testSearchIconOnAboutHome() throws {
        app.launch()
        if iPad() {
            throw XCTSkip("iPad does not have search icon")
        } else {
            waitForTabsButton()

            // Search icon is displayed.
            mozWaitForElementToExist(app.buttons[AccessibilityIdentifiers.Toolbar.searchButton])
            XCTAssertEqual(app.buttons[AccessibilityIdentifiers.Toolbar.searchButton].label, "Search")
            app.buttons[AccessibilityIdentifiers.Toolbar.searchButton].waitAndTap()

            let addressBar = urlBarAddress
            mozWaitForElementToExist(addressBar)
            XCTAssertTrue(addressBar.value(forKey: "hasKeyboardFocus") as? Bool ?? false)
            let keyboardCount = app.keyboards.count
            XCTAssert(keyboardCount > 0, "The keyboard is not shown")

            urlBarAddress.typeText("www.google.com\n")
            waitUntilPageLoad()

            // Reload icon is displayed.
            mozWaitForElementToExist(app.buttons[AccessibilityIdentifiers.Toolbar.addNewTabButton])
            XCTAssertEqual(app.buttons[AccessibilityIdentifiers.Toolbar.addNewTabButton].label, "New Tab")
            app.buttons[AccessibilityIdentifiers.Toolbar.addNewTabButton].waitAndTap()
            mozWaitForElementToNotExist(app.buttons[AccessibilityIdentifiers.Toolbar.addNewTabButton])
            app.buttons[AccessibilityIdentifiers.Browser.UrlBar.cancelButton].waitAndTap()
            mozWaitForElementToExist(app.buttons[AccessibilityIdentifiers.Toolbar.searchButton])
            XCTAssertEqual(app.buttons[AccessibilityIdentifiers.Toolbar.searchButton].label, "Search")
            app.buttons[AccessibilityIdentifiers.Toolbar.searchButton].waitAndTap()

            mozWaitForElementToExist(addressBar)
            XCTAssertTrue(addressBar.value(forKey: "hasKeyboardFocus") as? Bool ?? false)
            let keyboardsCount = app.keyboards.count
            XCTAssert(keyboardsCount > 0, "The keyboard is not shown")
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306989
    // Smoketest
    func testOpenTabsInSearchSuggestions() throws {
        let browserScreen = BrowserScreen(app: app)
        let toolbarScreen = ToolbarScreen(app: app)
        if #unavailable(iOS 16) {
            throw XCTSkip("Test fails intermittently for iOS 15")
        }
        // Go to localhost website and check the page displays correctly
        launchOpening("http://localhost:\(serverPort)/test-fixture/\(TestPages.findInPage)")
        // Open new tab
        validateSearchSuggestionText(typeText: "localhost")
        restartInBackground()
        // Open new tab
        browserScreen.assertCancelButtonOnUrlBarExists()
        toolbarScreen.assertTabsButtonExists()
        browserScreen.tapCancelButtonIfExist()
        validateSearchSuggestionText(typeText: "localhost")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306886
    // SmokeTest
    func testBottomViewURLBar_trendingRecentSearchesExperimentOff() throws {
        let toolbarScreen = ToolbarScreen(app: app)
        let browserScreen = BrowserScreen(app: app)
        let firefoxHomePageScreen = FirefoxHomePageScreen(app: app)

        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: "recent-searches-feature")
        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: "trending-searches-feature")
        if iPad() {
            throw XCTSkip("Toolbar option not available for iPad")
        } else {
            // Tap on toolbar bottom setting
            launchIntoSettings()
            navigator.goto(ToolbarSettings)
            navigator.performAction(Action.SelectToolbarBottom)
            navigator.goto(HomePanelsScreen)
            navigator.goto(URLBarOpen)
            // Workaround: closing the Google Lens tip leaves edit mode on without the keyboard, so refocus.
            // Remove once https://github.com/mozilla-mobile/firefox-ios/issues/36249 is fixed.
            if toolbarScreen.dismissGoogleLensTipIfPresented() {
                browserScreen.tapOnAddressBar()
            }

            // URL bar is moved to the bottom of the screen
            let menuSettingsButton = toolbarScreen.getToolbarSettingsMenuButtonElement()
            let firstTopSite = app.links.element(boundBy: 0)
            toolbarScreen.assertSettingsButtonExists()
            let urlBar = browserScreen.getAddressBarElement()
            XCTAssertTrue(urlBar.isAbove(element: menuSettingsButton))
            XCTAssertTrue(urlBar.isBelow(element: firstTopSite))

            // In a new tab, tap on the URL bar
            navigator.goto(NewTabScreen)
            navigator.nowAt(HomePanelsScreen)
            navigator.goto(URLBarOpen)
            urlBar.waitAndTap()

            // The URL bar is focused and the keyboard is displayed
            validateUrlHasFocusAndKeyboardIsDisplayed()

            // Open a website
            navigator.openURL("http://localhost:\(serverPort)/test-fixture/\(TestPages.findInPage)")

            // The keyboard is dismissed and page is correctly loaded
            let keyboardCount = app.keyboards.count
            XCTAssert(keyboardCount == 0, "The keyboard is shown")
            waitUntilPageLoad()

            // Tap on the URL bar
            urlBar.waitAndTap()

            // The URL bar is focused, Top Sites panel is displayed and the keyboard pops-up
            validateUrlHasFocusAndKeyboardIsDisplayed()
            firefoxHomePageScreen.assertTopSitesItemCellExist()

            // Tap the back icon <
            browserScreen.tapCancelButtonOnUrlBarExist()

            // The focused is dismissed from the URL bar
            browserScreen.assertKeyboardFocusState(isFocusedOniPad: false)
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4367103
    // SmokeTest
    func testBottomViewURLBar_trendingRecentSearchesExperimentOn() throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        let toolbarScreen = ToolbarScreen(app: app)
        let browserScreen = BrowserScreen(app: app)
        let searchScreen = SearchScreen(app: app)

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "recent-searches-feature")
        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "trending-searches-feature")
        if iPad() {
            throw XCTSkip("Toolbar option not available for iPad")
        } else {
            // Tap on toolbar bottom setting
            launchIntoSettings()
            navigator.goto(ToolbarSettings)
            navigator.performAction(Action.SelectToolbarBottom)
            navigator.goto(HomePanelsScreen)
            navigator.goto(URLBarOpen)

            // URL bar is moved to the bottom of the screen
            let menuSettingsButton = toolbarScreen.getToolbarSettingsMenuButtonElement()
            let firstTopSite = app.links.element(boundBy: 0)
            toolbarScreen.assertSettingsButtonExists()
            let urlBar = browserScreen.getAddressBarElement()
            XCTAssertTrue(urlBar.isAbove(element: menuSettingsButton))
            XCTAssertTrue(urlBar.isBelow(element: firstTopSite))

            // In a new tab, tap on the URL bar
            navigator.goto(NewTabScreen)
            navigator.nowAt(HomePanelsScreen)
            navigator.goto(URLBarOpen)
            urlBar.waitAndTap()

            // The URL bar is focused and the keyboard is displayed
            validateUrlHasFocusAndKeyboardIsDisplayed()

            // Open a website
            navigator.openURL("http://localhost:\(serverPort)/test-fixture/\(TestPages.findInPage)")

            // The keyboard is dismissed and page is correctly loaded
            let keyboardCount = app.keyboards.count
            XCTAssert(keyboardCount == 0, "The keyboard is shown")
            waitUntilPageLoad()

            // Tap on the URL bar
            urlBar.waitAndTap()

            // The URL bar is focused, Top Sites panel is displayed and the keyboard pops-up
            validateUrlHasFocusAndKeyboardIsDisplayed()
            searchScreen.assertTrendingSearchesSectionTitle(with: "Google")

            // Tap the back icon <
            browserScreen.tapCancelButtonOnUrlBarExist()

            // The focused is dismissed from the URL bar
            browserScreen.assertKeyboardFocusState(isFocusedOniPad: false)
        }
        */
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306942
    // Regression
    func testSearchSuggestions() throws {
        guard #available(iOS 17.0, *) else { return }

        // The engine is verified through the host shown in the address bar
        addLaunchArgument(jsonFileName: "searchTermInAddressBarOff", featureName: "toolbar-refactor-feature")
        // Tap on URL Bar and type "g"
        app.launch()
        typeTextAndValidateSearchSuggestions(text: "g", isSwitchOn: true)

        // Tap on the "Append Arrow button"
        app.tables.cells.buttons.firstMatch.waitAndTap()

        // The search suggestion fills the URL bar but does not conduct the search
        mozWaitForValueContains(urlBarAddress, value: "g")
        XCTAssertEqual(app.tables.cells.count, 4, "There should be 4 search suggestions")

        // Delete the text and type "g"
        app.buttons[AccessibilityIdentifiers.Browser.UrlBar.cancelButton].waitAndTap()
        typeTextAndValidateSearchSuggestions(text: "g", isSwitchOn: true)

        // Tap on the text letter "g"
        app.tables.cells.firstMatch.waitAndTap()
        waitUntilPageLoad()

        // The search is conducted through the default search engine
        let urlBar = app.textFields[AccessibilityIdentifiers.Browser.AddressToolbar.searchTextField]
        mozWaitForValueContains(urlBar, value: "google.com")

        // Disable "Show search suggestions" from Settings and type text in a new tab
        createNewTabAfterModifyingSearchSuggestions(turnOnSwitch: false)

        // No search suggestions are displayed
        // Firefox suggest adds 2, 3 more cells
        typeTextAndValidateSearchSuggestions(text: "g", isSwitchOn: false)

        // Enable "Show search suggestions" from Settings and type text in a new tab
        app.tables.cells.firstMatch.waitAndTap()
        waitUntilPageLoad()
        navigator.nowAt(BrowserTab)
        createNewTabAfterModifyingSearchSuggestions(turnOnSwitch: true)

        // Search suggestions are displayed
        // Firefox suggest adds 2, 3 more cells
        typeTextAndValidateSearchSuggestions(text: "g", isSwitchOn: true)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2576803
    // [Config] orientation:portrait, orientation:landscape
    // Smoketest
    func testFirefoxSuggest() {
        launchWithFirefoxSuggestRollout()

        // Create an open Tab
        navigator.openURL("localhost:\(serverPort)/test-fixture/\(TestPages.mozillaOrg)")
        waitUntilPageLoad()

        // Create some history
        navigator.openNewURL(urlString: "https://www.example.com")
        waitUntilPageLoad()
        waitForTabsButton()
        toolbarScreen.tapOnTabsButton()
        tabTrayScreen.closeTab(title: TestLabels.exampleDomain)
        tabTrayScreen.assertNewTabButtonExist()
        tabTrayScreen.tapOnNewTabButton()

        // Create a bookmark
        navigator.openNewURL(urlString: "localhost:\(serverPort)/test-fixture/\(TestPages.mozillaBook)")
        waitUntilPageLoad()
        navigator.performAction(Action.Bookmark)
        waitForTabsButton()
        toolbarScreen.tapOnTabsButton()
        tabTrayScreen.closeTab(title: TestLabels.mozillaBook)
        tabTrayScreen.assertNewTabButtonExist()
        tabTrayScreen.tapOnNewTabButton()

        for orientation in [UIDeviceOrientation.portrait, UIDeviceOrientation.landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            waitForRotation(to: orientation)
            waitForTabsButtonHittable()

            // Bug: Sponsored suggest may not show up on iPad
            // https://github.com/mozilla-mobile/firefox-ios/issues/35243
            if !iPad() {
                verifySearchSuggestion(searchTerm: "amazon",
                                       expectedMatch: "Amazon",
                                       hasFirefoxSuggest: true,
                                       isSponsored: true)
                // On iOS 27 the tabs button is not hittable after rotating with the URL bar still in edit mode
                browserScreen.dismissURLBarOverlay()
            }
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753093
    // Regression
    func testFirefoxSuggestPartialSponsored() {
        launchWithFirefoxSuggestRollout()
        verifySearchSuggestion(searchTerm: "amaz",
                               expectedMatch: "Amazon",
                               hasFirefoxSuggest: true,
                               isSponsored: true)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753076
    // Regression
    func testFirefoxSuggestPartialNonSponsored() {
        launchWithFirefoxSuggestRollout()
        verifySearchSuggestion(searchTerm: "fifa",
                               expectedMatch: "Wikipedia - FIFA",
                               hasFirefoxSuggest: true,
                               isSponsored: false)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753075
    // Regression
    func testFirefoxSuggestNonSponsoredUI() {
        let keyword = "fifa"
        let suggestionPrefix = "Wikipedia - FIFA"
        launchWithFirefoxSuggestRollout()

        // Step 1: A keyword triggers a non sponsored result in the Firefox Suggest section
        browserScreen.searchAndAssertSuggestResult(term: keyword, titlePrefix: suggestionPrefix, kind: .nonSponsored)

        // Step 2: The result sits at the bottom of the Firefox Suggest section, not marked as sponsored
        browserScreen.assertNonSponsoredSuggestRowUI(titlePrefix: suggestionPrefix)

        // Step 3: The non sponsored result is NOT displayed in private mode
        navigator.performAction(Action.CloseURLBarOpen)
        waitForTabsButtonHittable()
        navigator.goto(TabTray)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.goto(NewTabScreen)
        browserScreen.searchFromAddressBar(term: keyword)
        browserScreen.assertAddressBarContains(value: keyword)
        browserScreen.assertSuggestResult(titlePrefix: suggestionPrefix, kind: .nonSponsored, shouldExist: false)
        browserScreen.assertFirefoxSuggestHeader(shouldExist: false)
    }

    private func verifySearchSuggestion(searchTerm: String,
                                        expectedMatch: String = "",
                                        hasFirefoxSuggest: Bool = false,
                                        isSponsored: Bool = false) {
        let siteTable = app.tables["SiteTable"]
        browserScreen.searchFromAddressBar(term: searchTerm)

        for searchEngine in [
            "Bing search", "DuckDuckGo search", "Perplexity search", "Wikipedia (en) search", "eBay search"
        ] {
            mozWaitForElementToExist(app.scrollViews.buttons[searchEngine])
        }

        // Search engine suggestions
        mozWaitForElementToExist(siteTable.otherElements["Google Search"])
        mozWaitForElementToExist(siteTable.staticTexts[searchTerm])

        // Firefox Suggest is displayed
        if hasFirefoxSuggest {
            // A suggest query interrupted while the term is still being typed is dropped silently and
            // never retried, so the term is retyped to trigger a fresh one.
            let match = app.tables.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@", expectedMatch)
            ).firstMatch
            var attemptsLeft = 2
            while attemptsLeft > 0, !mozWaitForElementToExist(match, timeout: 5, failOnTimeout: false) {
                attemptsLeft -= 1
                browserScreen.searchFromAddressBar(term: searchTerm)
            }
            let firefoxSuggestHeader = siteTable.otherElements["Firefox Suggest"]
            scrollSuggestionsIfLandscape(to: firefoxSuggestHeader)
            mozWaitForElementToExist(firefoxSuggestHeader)
            mozWaitForElementToExist(match)
        } else {
            mozWaitForElementToNotExist(siteTable.otherElements["Firefox Suggest"])
        }

        if isSponsored {
            mozWaitForElementToExist(siteTable.staticTexts["Sponsored"])
        } else {
            mozWaitForElementToNotExist(siteTable.staticTexts["Sponsored"])
        }
    }

    private func launchWithFirefoxSuggestRollout() {
        app.launch()
        waitForTabsButtonHittable()
        enrollInFirefoxSuggestRollout()
    }

    /// Section headers below the fold of the short landscape table lose their identifier, so they
    /// only match once scrolled into view.
    private func scrollSuggestionsIfLandscape(to element: XCUIElement) {
        guard XCUIDevice.shared.orientation == UIDeviceOrientation.landscapeLeft else { return }
        scrollToElement(element, swipeableElement: app.tables["SiteTable"], maxNumberOfScreenSwipes: 5)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3209706
    // Regression
    func testDefaultSearchEngines() {
        launchIntoSettings()
        navigator.goto(SearchSettings)
        searchSettingsScreen.assertDefaultSearchEngineSectionExists()
        searchSettingsScreen.assertAlternativeSearchEnginesSectionExists()
        for searchEngine in ["Google", "Bing", "DuckDuckGo", "Perplexity", "Wikipedia (en)", "eBay"] {
            searchSettingsScreen.assertSearchEngineExists(named: searchEngine)
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753092
    // Regression
    func testFirefoxSuggestionsLandscapePrivate() {
        launchWithFirefoxSuggestRollout()

        // Step 1: Type a keyword that trigers a sponsored result
        browserScreen.searchFromAddressBar(term: "Amazon")

        // Step 2: Sponsored result should be specified
        browserScreen.assertSuggestResult(titlePrefix: "Amazon.com - Official Site", kind: .sponsored, shouldExist: true)

        // Step 3: Turn the device to landscape and observe the sponsored result
        settingsScreen.rotateDevice(to: .landscapeLeft)
        browserScreen.assertSuggestResult(titlePrefix: "Amazon.com - Official Site", kind: .sponsored, shouldExist: true)
        navigator.performAction(Action.CloseURLBarOpen)

        // Step 4: Trigger a sponsored result in private mode
        // Sponsored result is NOT displayed
        settingsScreen.rotateDevice(to: .portrait)
        waitForTabsButtonHittable()
        navigator.goto(TabTray)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.goto(NewTabScreen)
        browserScreen.searchFromAddressBar(term: "Amazon")
        browserScreen.assertSuggestResult(titlePrefix: "Amazon.com - Official Site", kind: .sponsored, shouldExist: false)
    }

    private func turnOnOffSearchSuggestions(turnOnSwitch: Bool) {
        let showSearchSuggestions = app.switches[AccessibilityIdentifiers.Settings.Search.showSearchSuggestions]
        mozWaitForElementToExist(showSearchSuggestions)
        let switchValue = showSearchSuggestions.value
        if switchValue as? String == "0", true && turnOnSwitch == true {
            showSearchSuggestions.waitAndTap()
        } else if switchValue as? String == "1", true && turnOnSwitch == false {
            showSearchSuggestions.waitAndTap()
        }
    }

    private func createNewTabAfterModifyingSearchSuggestions(turnOnSwitch: Bool) {
        navigator.nowAt(BrowserTab)
        navigator.goto(SearchSettings)
        turnOnOffSearchSuggestions(turnOnSwitch: turnOnSwitch)
        navigator.nowAt(SearchSettings)
        navigator.goto(BrowserTab)
        navigator.createNewTab()
        navigator.nowAt(NewTabScreen)
    }

    private func typeTextAndValidateSearchSuggestions(text: String, isSwitchOn: Bool) {
        typeOnSearchBar(text: text)
        // Search suggestions are shown
        let appendArrowBtn = app.tables.cells.buttons
        if isSwitchOn {
            mozWaitForElementToExist(app.staticTexts.elementContainingText("google"))
            mozWaitForElementToExist(app.tables["SiteTable"].staticTexts["Google Search"])
            XCTAssertTrue(app.staticTexts.elementContainingText("google").exists)
            mozWaitForElementToExist(app.tables.cells.staticTexts["g"])
            XCTAssertTrue(appendArrowBtn.count == 3)
        } else {
            mozWaitForElementToNotExist(app.tables.buttons[StandardImageIdentifiers.Large.appendUpLeft])
            mozWaitForElementToExist(app.tables["SiteTable"].staticTexts["Firefox Suggest"])
            mozWaitForElementToExist(app.tables.cells.firstMatch)
            // If "Append Arrow buttons" are missing, then google search suggestions are missing
            mozWaitForElementToNotExist(appendArrowBtn.element)
            mozWaitForElementToNotExist(app.tables.cells.staticTexts["g"])
        }
    }

    private func validateUrlHasFocusAndKeyboardIsDisplayed() {
        let addressBar = urlBarAddress
        XCTAssertTrue(addressBar.value(forKey: "hasKeyboardFocus") as? Bool ?? false)
        let keyboardCount = app.keyboards.count
        XCTAssert(keyboardCount > 0, "The keyboard is not shown")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753105
    // Regression
    func testPrivateModeSearchSuggestsOnOffAndGeneralSearchSuggestsOn() {
        launchIntoSettings()
        navigator.goto(SearchSettings)
        navigator.nowAt(SearchSettings)

        // By default, disable search suggest in private mode
        let privateModeSearchSuggestSwitch = app.otherElements.tables.cells[
            AccessibilityIdentifiers.Settings.Search.showPrivateSuggestions
        ].switches.firstMatch
        mozWaitForElementToExist(privateModeSearchSuggestSwitch)

        app.navigationBars["Search"].buttons["Settings"].tap()
        app.navigationBars["Settings"].buttons[AccessibilityIdentifiers.Settings.navigationBarItem].tap()

        navigator.nowAt(NewTabScreen)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.goto(URLBarOpen)
        urlBarAddress.typeText("ex")

        let dimmingView = app.otherElements[AccessibilityIdentifiers.PrivateMode.dimmingView]
        mozWaitForElementToExist(dimmingView)

        // Enable search suggest in private mode
        navigator.goto(SearchSettings)
        navigator.nowAt(SearchSettings)

        mozWaitForElementToNotExist(app.tables["SiteTable"])
        mozWaitForElementToExist(privateModeSearchSuggestSwitch)
        privateModeSearchSuggestSwitch.tap()

        app.navigationBars["Search"].buttons["Settings"].tap()
        app.navigationBars["Settings"].buttons[AccessibilityIdentifiers.Settings.navigationBarItem].tap()

        navigator.nowAt(NewTabScreen)
        navigator.goto(URLBarOpen)
        urlBarAddress.typeText("ex")

        mozWaitForElementToNotExist(dimmingView)
        mozWaitForElementToExist(app.tables["SiteTable"])
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3374353
    // Regression
    func testPrivateModeSearchSuggestsOnOffAndGeneralSearchSuggestsOff() {
        launchIntoSettings()
        // Disable general search suggests
        navigator.goto(SearchSettings)
        navigator.nowAt(SearchSettings)
        app.tables.switches["Show Search Suggestions"].waitAndTap()

        // By default, disable search suggest in private mode
        let privateModeSearchSuggestSwitch = app.otherElements.tables.cells[
            AccessibilityIdentifiers.Settings.Search.showPrivateSuggestions
        ].switches.firstMatch
        mozWaitForElementToExist(privateModeSearchSuggestSwitch)

        app.navigationBars["Search"].buttons["Settings"].tap()
        app.navigationBars["Settings"].buttons[AccessibilityIdentifiers.Settings.navigationBarItem].tap()

        navigator.nowAt(NewTabScreen)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.performAction(Action.OpenNewTabFromTabTray)
        navigator.nowAt(BrowserTab)
        navigator.goto(URLBarOpen)
        urlBarAddress.typeText("ex")

        let dimmingView = app.otherElements[AccessibilityIdentifiers.PrivateMode.dimmingView]
        mozWaitForElementToExist(dimmingView)

        // Enable search suggest in private mode
        navigator.goto(SearchSettings)
        navigator.nowAt(SearchSettings)

        mozWaitForElementToNotExist(app.tables["SiteTable"])
        mozWaitForElementToExist(privateModeSearchSuggestSwitch)
        privateModeSearchSuggestSwitch.tap()

        app.navigationBars["Search"].buttons["Settings"].tap()
        app.navigationBars["Settings"].buttons[AccessibilityIdentifiers.Settings.navigationBarItem].tap()

        navigator.nowAt(NewTabScreen)
        navigator.goto(URLBarOpen)
        urlBarAddress.typeText("ex")

        mozWaitForElementToNotExist(dimmingView)
        mozWaitForElementToExist(app.tables["SiteTable"])
    }

    // MARK: - Pre Search (Trending Searches + Recent Searches)
    // https://mozilla.testrail.io/index.php?/cases/view/4467172
    func testTrendingSearches_trendingSearchesExperimentOn() throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        if !isFennec {
            throw XCTSkip("Skipping test because trending search is off on Firefox")
        }

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "trending-searches-feature")

        app.launch()

        navigateToWebPage()

        browserScreen.assertAddressBarExists()
        browserScreen.tapOnAddressBar()

        // Trending Search appears
        searchScreen.assertSearchTableVisible()
        searchScreen.assertTrendingSearchesSectionTitle(with: "Google")
        searchScreen.tapOnFirstCell()

        waitUntilPageLoad()

        let url = app.textFields[AccessibilityIdentifiers.Browser.AddressToolbar.searchTextField]
        mozWaitForElementToExist(url)
        browserScreen.assertAddressBarContains(value: "google")
        */
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4467171
    func testTrendingSearchesSettingsToggleOn_trendingSearchesExperimentOn() throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        if !isFennec {
            throw XCTSkip("Skipping test because trending search is off on Firefox")
        }

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "trending-searches-feature")
        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: "recent-searches-feature")

        launchIntoSettings()
        navigator.goto(SearchSettings)
        navigator.nowAt(SearchSettings)

        // By default, Trending Searches is Enabled
        searchSettingsScreen.assertTrendingSearchesSwitchIsOn()
        searchSettingsScreen.assertRecentSearchesSwitchDoesNotExist()

        searchSettingsScreen.assertNavBarVisible()

        dismissSearchSettingsScreen()

        navigateToWebPage()

        browserScreen.assertAddressBarExists()
        browserScreen.tapOnAddressBar()
        searchScreen.assertTrendingSearchesSectionTitle(with: "Google")
        */
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4467170
    func testTrendingSearchesSettingsToggleOff_trendingSearchesExperimentOn() throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        if !isFennec {
            throw XCTSkip("Skipping test because trending search is off on Firefox")
        }

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "trending-searches-feature")
        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: "recent-searches-feature")
        launchIntoSettings()

        navigator.goto(SearchSettings)
        navigator.nowAt(SearchSettings)

        searchSettingsScreen.assertTrendingSearchesSwitchIsOn()
        searchSettingsScreen.assertRecentSearchesSwitchDoesNotExist()

        // Disable Trending Searches in Settings
        searchSettingsScreen.tapOnTrendingSearchesSwitch()

        dismissSearchSettingsScreen()

        navigateToWebPage()

        browserScreen.assertAddressBarExists()
        browserScreen.tapOnAddressBar()
        searchScreen.assertTrendingSearchesSectionTitleDoesNotExist(with: "Google")
        */
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4467169
    func testTrendingSearches_afterClearingURL_trendingSearchesExperimentOn() throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        if !isFennec {
            throw XCTSkip("Skipping test because trending search is off on Firefox")
        }

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "trending-searches-feature")

        app.launch()

        navigateToWebPage()

        typeOnSearchBar(text: "example")

        // Search Suggestions appears
        searchScreen.assertSearchSectionVisible(with: "Google")

        browserScreen.assertAddressBarExists()
        browserScreen.tapOnAddressBar()
        browserScreen.clearURL()

        // Trending Search appears
        searchScreen.assertTrendingSearchesSectionTitle(with: "Google")
        searchScreen.tapOnFirstCell()
        waitUntilPageLoad()

        browserScreen.assertAddressBarContains(value: "google")
        */
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4467168
    func testRecentSearches_recentSearchesExperimentOn()  throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        if !isFennec {
            throw XCTSkip("Skipping test because recent search is off on Firefox")
        }

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "recent-searches-feature")

        app.launch()
        navigateToWebPage()

        enterTextOnSearchBar(text: "example")

        browserScreen.tapOnAddressBar()
        browserScreen.clearURL()

        // Recent Search appears
        searchScreen.assertSearchTableVisible()
        searchScreen.assertRecentSearchesSectionTitle()
        searchScreen.tapOnFirstCell()

        waitUntilPageLoad()

        browserScreen.assertAddressBarContains(value: "google")
        */
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4467167
    func testRecentSearchesWithNoRecentSearches_recentSearchesExperimentOn() throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        if !isFennec {
            throw XCTSkip("Skipping test because recent search is off on Firefox")
        }

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "recent-searches-feature")

        app.launch()
        navigateToWebPage()

        browserScreen.assertAddressBarExists()
        browserScreen.tapOnAddressBar()

        searchScreen.assertSearchTableVisible()
        searchScreen.assertRecentSearchesSectionTitleDoesNotExist()
        */
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4467166
    func testRecentSearchesSettingsToggleOn_recentSearchesExperimentOn() throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        if !isFennec {
            throw XCTSkip("Skipping test because recent search is off on Firefox")
        }

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "recent-searches-feature")
        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: "trending-searches-feature")

        app.launch()

        enterTextOnSearchBar(text: "example")

        navigator.goto(SearchSettings)
        navigator.nowAt(SearchSettings)

        // By default, enable trending searches
        searchSettingsScreen.assertRecentSearchesSwitchIsOn()
        searchSettingsScreen.assertTrendingSearchesSwitchDoesNotExist()

        searchSettingsScreen.assertNavBarVisible()

        dismissSearchSettingsScreen()

        navigateToWebPage()

        browserScreen.tapOnAddressBar()
        searchScreen.assertRecentSearchesSectionTitle()
        */
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4467165
    func testRecentSearchesSettingsToggleOff_recentSearchesExperimentOn() throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        if !isFennec {
            throw XCTSkip("Skipping test because recent search is off on Firefox")
        }

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "recent-searches-feature")
        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: "trending-searches-feature")
        app.launch()

        enterTextOnSearchBar(text: "example")

        navigator.goto(SearchSettings)
        navigator.nowAt(SearchSettings)

        searchSettingsScreen.assertRecentSearchesSwitchIsOn()
        searchSettingsScreen.assertTrendingSearchesSwitchDoesNotExist()

        // Disable Recent Searches in Settings
        searchSettingsScreen.tapOnRecentSearchesSwitch()

        dismissSearchSettingsScreen()

        navigateToWebPage()

        browserScreen.tapOnAddressBar()
        searchScreen.assertRecentSearchesSectionTitleDoesNotExist()
        */
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4467164
    func testTrendingSearchesAndRecentSearchesSettingsToggleOn_trendingSearchesAndRecentSearchesExperimentOn() throws {
        throw XCTSkip("Pre Search experiment (Trending + Recent Searches) is on hold")
        /*
        if !isFennec {
            throw XCTSkip("Skipping test because trending search is off on Firefox")
        }

        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "trending-searches-feature")
        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: "recent-searches-feature")

        app.launch()

        enterTextOnSearchBar(text: "example")

        navigator.goto(SearchSettings)
        navigator.nowAt(SearchSettings)

        // Both Recent Searches + Trending Searches are On
        searchSettingsScreen.assertTrendingSearchesSwitchIsOn()
        searchSettingsScreen.assertRecentSearchesSwitchIsOn()

        dismissSearchSettingsScreen()
        navigateToWebPage()

        browserScreen.assertAddressBarExists()
        browserScreen.tapOnAddressBar()
        searchScreen.assertTrendingSearchesSectionTitle(with: "Google")
        searchScreen.assertRecentSearchesSectionTitle()
        */
    }

    private func dismissSearchSettingsScreen() {
        searchSettingsScreen.tapOnBackButton()
        settingsScreen.closeSettingsWithDoneButton()
    }

    private func navigateToWebPage() {
        let urlPath = path(forTestPage: "https://www.mozilla.org/en-US/")
        enterTextOnSearchBar(text: urlPath)
        waitUntilPageLoad()
    }
}
