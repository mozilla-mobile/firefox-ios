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

    override func setUp() async throws {
        try await super.setUp()
        toolbarScreen = ToolbarScreen(app: app)
        browserScreen = BrowserScreen(app: app)
        settingsScreen = SettingScreen(app: app)
        searchSettingsScreen = SearchSettingsScreen(app: app)
        searchScreen = SearchScreen(app: app)
        tabTrayScreen = TabTrayScreen(app: app)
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
        navigator.openURL(path(forTestPage: TestPages.mozillaBook))
        waitUntilPageLoad()
        mozWaitForElementToExist(app.webViews.staticTexts["cloud"])
        // Select some text and long press to find the option
        app.webViews.staticTexts["cloud"].press(forDuration: 1)
        // Click on the > button to get to that option only on iPhone
        if #available(iOS 26, *) {
            while !app.collectionViews.buttons["Search with Firefox"].exists {
                app.buttons["Forward"].firstMatch.waitAndTap()
                waitForElementsToExist(
                    [
                        app.buttons["Forward"].firstMatch,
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
                               expectedMatch: "Wikipedia - FIFA World Cup",
                               hasFirefoxSuggest: true,
                               isSponsored: false)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2753075
    // Regression
    func testFirefoxSuggestNonSponsoredUI() {
        let keyword = "fifa"
        let suggestion = "Wikipedia - FIFA World Cup"
        launchWithFirefoxSuggestRollout()

        // Step 1: A keyword triggers a non sponsored result in the Firefox Suggest section
        browserScreen.searchAndAssertSuggestResult(term: keyword, title: suggestion, kind: .nonSponsored)

        // Step 2: The result sits at the bottom of the Firefox Suggest section, not marked as sponsored
        browserScreen.assertNonSponsoredSuggestRowUI(title: suggestion)

        // Step 3: The non sponsored result is NOT displayed in private mode
        navigator.performAction(Action.CloseURLBarOpen)
        waitForTabsButtonHittable()
        navigator.goto(TabTray)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.goto(NewTabScreen)
        browserScreen.searchFromAddressBar(term: keyword)
        browserScreen.assertAddressBarContains(value: keyword)
        browserScreen.assertSuggestResult(title: suggestion, kind: .nonSponsored, shouldExist: false)
        browserScreen.assertFirefoxSuggestHeader(shouldExist: false)
    }

    private func verifySearchSuggestion(searchTerm: String,
                                        expectedMatch: String = "",
                                        hasFirefoxSuggest: Bool = false,
                                        isSponsored: Bool = false) {
        let siteTable = app.tables["SiteTable"]
        typeSearchTerm(searchTerm)

        for searchEngine in [
            "Bing search", "DuckDuckGo search", "Perplexity search", "Wikipedia (en) search", "eBay search"
        ] {
            mozWaitForElementToExist(app.scrollViews.buttons[searchEngine])
        }

        // Search engine suggestions
        mozWaitForElementToExist(siteTable.otherElements["Google Search"])
        mozWaitForElementToExist(siteTable.staticTexts[searchTerm])
        scrollSuggestionsIfLandscape()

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
                typeSearchTerm(searchTerm)
                scrollSuggestionsIfLandscape()
            }
            mozWaitForElementToExist(siteTable.otherElements["Firefox Suggest"])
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

    /// Clears the address bar before typing, so the term can be retyped without appending to itself.
    private func typeSearchTerm(_ searchTerm: String) {
        browserScreen.tapOnAddressBar()
        browserScreen.tapClearButtonIfExists()
        browserScreen.typeOnSearchBar(text: searchTerm)
    }

    private func scrollSuggestionsIfLandscape() {
        if XCUIDevice.shared.orientation == UIDeviceOrientation.landscapeLeft {
            app.tables["SiteTable"].swipeUp()
        }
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
        browserScreen.assertSuggestResult(title: "Amazon.com - Official Site", kind: .sponsored, shouldExist: true)

        // Step 3: Turn the device to landscape and observe the sponsored result
        settingsScreen.rotateDevice(to: .landscapeLeft)
        browserScreen.assertSuggestResult(title: "Amazon.com - Official Site", kind: .sponsored, shouldExist: true)
        navigator.performAction(Action.CloseURLBarOpen)

        // Step 4: Trigger a sponsored result in private mode
        // Sponsored result is NOT displayed
        settingsScreen.rotateDevice(to: .portrait)
        waitForTabsButtonHittable()
        navigator.goto(TabTray)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.goto(NewTabScreen)
        browserScreen.searchFromAddressBar(term: "Amazon")
        browserScreen.assertSuggestResult(title: "Amazon.com - Official Site", kind: .sponsored, shouldExist: false)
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

// E02b uses the real launch-argument helper and loader, with an opt-in read-only
// app probe. A missing filename is the only injected fault; no flag is forced by the probe.
@MainActor
final class FeatureConfigurationExperimentTests: FeatureFlaggedTestBase {
    private let feature = "tab-tray-ui-experiments"
    private let missingFile = "E02b_missing_defaultEnabledOff"
    private var baselineArguments: [String] = []

    override func setUp() async throws {
        try await super.setUp()
        // A fail-fast assertion in this async experiment stalled the initial runner at teardown.
        // Record failures normally; explicit guards stop invalid preconditions from continuing.
        continueAfterFailure = true
        XCTAssertFalse(iPad(), "E02b controls target the iPhone tab-tray layouts")
        baselineArguments = app.launchArguments
        app.launchEnvironment["E02B_FEATURE_PROBE"] = "1"
    }

    func testValidEnabledResource() async throws {
        _ = try await runPhase("valid-enabled", resource: "defaultEnabledOn", expectedEnabled: true)
    }

    func testValidDisabledResource() async throws {
        _ = try await runPhase("valid-disabled", resource: "defaultEnabledOff", expectedEnabled: false)
    }

    func testMissingDisabledResourceAfterEnabledBaseline() async throws {
        // Check the opposite baseline in this same case; never infer it from another test's order.
        guard try await runPhase("baseline-no-override", resource: nil, expectedEnabled: true) else { return }
        app.terminate()
        _ = try await runPhase("missing-disabled", resource: missingFile, expectedEnabled: false)
    }

    private func uiSample() -> [String: Bool] {
        [
            "trayExists": app.otherElements[AccessibilityIdentifiers.TabTray.tabsTray].exists,
            "customRegularExists": app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)1"].exists,
            "customPrivateExists": app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)0"].exists,
            "legacySelectorExists": app.segmentedControls[AccessibilityIdentifiers.TabTray.navBarSegmentedControl].exists,
            "legacyTitleExists": app.staticTexts["Open Tabs"].exists
        ]
    }

    // The disabled layout has a visible Open Tabs title. The segmented-control query
    // failed in calibration despite the correct UI and effective flag; keep it diagnostic only.
    // This experiment targets the recorded English iPhone configuration.
    private func matches(_ sample: [String: Bool], enabled: Bool) -> Bool {
        sample["trayExists"] == true && sample["customRegularExists"] == enabled &&
        sample["customPrivateExists"] == enabled && sample["legacyTitleExists"] == !enabled
    }

    private func waitForRequestedUI(enabled: Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in
            matches(uiSample(), enabled: enabled)
        }, object: nil)
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
    }

    private func runPhase(_ phase: String, resource: String?, expectedEnabled: Bool) async throws -> Bool {
        // Give every launch one request. This avoids confounding the missing-file experiment
        // with the helper's separate repeated-argument accumulation behavior.
        app.launchArguments = baselineArguments
        launchArguments = baselineArguments
        if let resource { addLaunchArgument(jsonFileName: resource, featureName: feature) }
        let requestedArguments = app.launchArguments
        app.launch()
        guard app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
            .waitForExistence(timeout: 15) else {
            XCTFail("Precondition: require an independently identified home screen")
            return false
        }
        app.buttons[AccessibilityIdentifiers.Toolbar.tabsButton].tap()
        let beforeWait = uiSample()
        let waited = waitForRequestedUI(enabled: expectedEnabled)
        let beforeProbe = uiSample()

        // Read the getters only after the app has built its tray. This probe does not repair
        // configuration, change flags, alter the UI, or reject missing input for the loader.
        let url = try XCTUnwrap(URL(string: "http://localhost:\(serverPort)/e02b/feature-state"))
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, "Probe must be reachable")
        let receipt = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let afterProbe = uiSample()
        let injected = receipt["injectedFeatureNames"] as? [String] ?? []
        let effectiveMatches = receipt["nimbusEnabled"] as? Bool == expectedEnabled &&
            receipt["providerEnabled"] as? Bool == expectedEnabled &&
            receipt["displayExperimentUI"] as? Bool == expectedEnabled
        let uiMatches = waited && matches(beforeProbe, enabled: expectedEnabled) &&
            matches(afterProbe, enabled: expectedEnabled)
        let resourceAccepted = resource == nil || injected.contains(feature)
        let evidence: [String: Any] = [
            "experiment": "E02b-feature-configuration-v3", "test": name, "phase": phase,
            "requestedResource": resource ?? "none", "requestedFeature": feature,
            "expectedEnabled": expectedEnabled, "requestedLaunchArguments": requestedArguments,
            "uiBeforeWait": beforeWait, "uiBeforeProbe": beforeProbe, "uiAfterProbe": afterProbe,
            "waitCompleted": waited, "receipt": receipt,
            "effectiveMatchesRequest": effectiveMatches, "uiMatchesRequest": uiMatches,
            "resourceAccepted": resourceAccepted,
            "contractHolds": effectiveMatches && uiMatches && resourceAccepted
        ]
        let evidenceData = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: evidenceData, uniformTypeIdentifier: "public.json")
        attachment.name = "E02b-\(phase)-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        print("E02B_EVIDENCE " + String(decoding: evidenceData, as: UTF8.self))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E02b-\(phase)"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        // Capture after all measurements; diagnostic hierarchy is never reused for interaction.
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "E02b-\(phase)-hierarchy.txt"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)

        XCTAssertEqual(receipt["loaderReturned"] as? Bool, true, "Loader must have returned")
        XCTAssertTrue(effectiveMatches && uiMatches && resourceAccepted,
                      "FEATURE_CONFIGURATION_CONTRACT_VIOLATION: \(phase); requested setting must be loaded and effective")
        return effectiveMatches && uiMatches && resourceAccepted
    }
}

// E03 distinguishes a retained query handle from a captured observation and fixed coordinates.
// All injected changes use the real menu reload path. They are not natural-flake measurements.
@MainActor
final class UIReplacementExperimentTests: FeatureFlaggedTestBase {
    private var boundaries: [[String: Any]] = []

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = true
        app.launchEnvironment["E03_MENU_PROBE"] = name.contains("Uninstrumented") ? "0" : "1"
    }

    func testUninstrumentedNamedControl() async throws { try await exercise("uninstrumented", instrumented: false) }
    func testNaturalNamedControl() async throws { try await exercise("natural") }
    func testMappaNamedLocatorAfterReplacement() async throws { try await exercise("named-replacement") }
    func testCapturedCoordinateAfterReplacement() async throws { try await exercise("captured-coordinate") }
    func testWaitAndTapDuringReloadBurst() async throws { try await exercise("burst") }

    private func mark(_ name: String) {
        boundaries.append(["name": name, "testUptime": ProcessInfo.processInfo.systemUptime])
    }

    private func request(_ resource: String, command: Bool = false) async throws -> [String: Any] {
        let url = try XCTUnwrap(URL(string: "http://localhost:\(serverPort)/e03/\(resource)"))
        var request = URLRequest(url: url)
        request.httpMethod = command ? "POST" : "GET"
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let start = ProcessInfo.processInfo.systemUptime
        let (data, response) = try await URLSession.shared.data(for: request)
        let end = ProcessInfo.processInfo.systemUptime
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let receipt = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        boundaries.append(["name": "request:\(resource)", "testSend": start, "testReceive": end,
                           "appUptime": receipt["appUptime"] ?? -1])
        if command { XCTAssertEqual(receipt["accepted"] as? Bool, true, "Injection/marker must be accepted") }
        return receipt
    }

    private func waitForEither(_ bookmarks: XCUIElement, _ history: XCUIElement) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            bookmarks.exists || history.exists
        }, object: nil)], timeout: 5) == .completed
    }

    private func exercise(_ mode: String, instrumented: Bool = true) async throws {
        app.launch()
        guard app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
            .waitForExistence(timeout: 15) else { XCTFail("Require home before menu experiment"); return }
        // The graph creates its named element handles before this menu is presented.
        navigator.nowAt(NewTabScreen)
        navigator.goto(BrowserTabMenu)
        let named = app.tables.cells.buttons[AccessibilityIdentifiers.MainMenu.bookmarks]
        guard named.waitForExistence(timeout: 10), named.isHittable else {
            XCTFail("Require an actionable Bookmarks control before the challenge"); return
        }
        if instrumented { _ = try await request("before-observation", command: true) }
        mark("snapshot.begin")
        let captured = try named.snapshot()
        let initialValue = captured.value as? String ?? ""
        let initialIdentifier = captured.identifier
        let frame = captured.frame
        mark("snapshot.returned")
        if instrumented { _ = try await request("after-observation", command: true) }
        XCTAssertEqual(initialIdentifier, AccessibilityIdentifiers.MainMenu.bookmarks)
        if instrumented {
            guard initialValue.hasPrefix("E03:") else { XCTFail("Require generation tag in snapshot"); return }
        }
        if mode == "named-replacement" || mode == "captured-coordinate" {
            _ = try await request("swap", command: true)
        }
        if instrumented { _ = try await request("before-action", command: true) }
        if mode == "burst" { _ = try await request("burst", command: true) }
        mark("action.begin")
        if mode == "named-replacement" {
            navigator.goto(LibraryPanel_Bookmarks)
        } else if mode == "captured-coordinate" {
            // This deliberately freezes screen coordinates from the old snapshot. It is not
            // equivalent to an element-relative XCUICoordinate that can re-resolve its reference.
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        } else {
            named.waitAndTap()
        }
        mark("action.returned")
        if instrumented { _ = try await request("after-action", command: true) }
        let bookmarks = app.tables["Bookmarks List"]
        let history = app.tables[AccessibilityIdentifiers.LibraryPanels.HistoryPanel.tableView]
        let arrived = waitForEither(bookmarks, history)
        let observedBookmarks = bookmarks.exists
        let observedHistory = history.exists
        let receipt = instrumented ? try await request("state") : [:]
        let events = receipt["events"] as? [[String: Any]] ?? []
        let taps = events.filter { $0["kind"] as? String == "tap-handler" }
        let correctRecipient = !instrumented || (taps.count == 1 &&
            taps.first?["identifier"] as? String == AccessibilityIdentifiers.MainMenu.bookmarks)
        let evidence: [String: Any] = [
            "experiment": "E03-v1", "test": name, "mode": mode, "instrumented": instrumented,
            "capturedIdentifier": initialIdentifier, "capturedValue": initialValue,
            "capturedValueAfterAction": captured.value as? String ?? "",
            "capturedFrame": [frame.origin.x, frame.origin.y, frame.width, frame.height],
            "boundaries": boundaries, "receipt": receipt,
            "navigatorScreen": navigator.screenState,
            "arrivalWaitCompleted": arrived, "bookmarksVisible": observedBookmarks,
            "historyVisible": observedHistory, "correctRecipient": correctRecipient,
            "contractHolds": arrived && observedBookmarks && !observedHistory && correctRecipient
        ]
        let data = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "E03-\(mode)-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E03-\(mode)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        print("E03_RESULT \(mode) bookmarks=\(observedBookmarks) history=\(observedHistory) correctRecipient=\(correctRecipient)")
        if instrumented { XCTAssertEqual(receipt["dropped"] as? Int, 0, "Journal must not truncate") }
        XCTAssertTrue(arrived && observedBookmarks && !observedHistory && correctRecipient,
                      "OBSERVATION_ACTION_CONTRACT_VIOLATION: \(mode); require Bookmarks recipient and destination")
    }
}

// E04 runs ordinary XCTest lifecycles, including one deliberate body failure.
// Fresh instances test isolation; the final case separately exercises helper reuse.
@MainActor
final class ConfigurationLifecycleExperimentTests: FeatureFlaggedTestBase {
    private let feature = "tab-tray-ui-experiments"
    private let instanceID = UUID().uuidString
    private var initialArguments: [String] = []
    private static var lifecycle: [[String: Any]] = []

    override func setUp() async throws {
        try await super.setUp()
        // Keep the intentional failure reportable without the earlier async fail-fast stall.
        continueAfterFailure = true
        initialArguments = app.launchArguments
        app.launchEnvironment["E02B_FEATURE_PROBE"] = "1"
        XCTAssertFalse(iPad(), "E04 is calibrated for the English iPhone tab tray")
        XCTAssertFalse(initialArguments.contains { $0.starts(with: LaunchArguments.LoadExperiment) },
                       "A fresh XCTest instance must not inherit a prior test's feature arguments")
    }

    override func tearDown() async throws {
        let before = app.state.rawValue
        // XCTest calls this override; this is not a manual simulation of cleanup.
        try await super.tearDown()
        let stopped = app.wait(for: .notRunning, timeout: 5)
        let entry: [String: Any] = [
            "test": name, "instanceID": instanceID, "runnerPID": ProcessInfo.processInfo.processIdentifier,
            "stateBeforeSuper": before, "stateAfterSuper": app.state.rawValue,
            "notRunningAfterSuper": stopped, "initialArguments": initialArguments,
            "finalArguments": app.launchArguments, "storedArguments": launchArguments,
            "testSucceeded": testRun?.hasSucceeded ?? false
        ]
        Self.lifecycle.append(entry)
        let data = try JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys, .prettyPrinted])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "E04-lifecycle.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(stopped, "BaseTestCase teardown must terminate the application")
    }

    func test01EnabledThenBodyFailure() async throws {
        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: feature)
        guard try await runPhase("A-before-body-failure", resource: "defaultEnabledOn", expectedEnabled: true) else {
            return
        }
        // This is an intentional XCTest failure, never an expected-failure suppression.
        XCTFail("E04_INTENTIONAL_BODY_FAILURE: verify actual teardown and the next test's setup")
    }

    func test02DisabledFreshInstance() async throws {
        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: feature)
        _ = try await runPhase("B-fresh-after-failure", resource: "defaultEnabledOff", expectedEnabled: false)
    }

    func test03EnabledFreshInstance() async throws {
        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: feature)
        _ = try await runPhase("A-fresh-after-B", resource: "defaultEnabledOn", expectedEnabled: true)
    }

    func test04RepeatedConfigurationThenSetupReplay() async throws {
        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: feature)
        guard try await runPhase("reuse-A", resource: "defaultEnabledOn", expectedEnabled: true) else { return }
        app.terminate()
        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: feature)
        guard try await runPhase("reuse-B-before-replay", resource: "defaultEnabledOff", expectedEnabled: false) else {
            return
        }
        app.terminate()
        // No new feature request: replay the existing setup helper. It should preserve B.
        // This deliberately composes public harness helpers, not an existing full test.
        setUpLaunchArguments()
        _ = try await runPhase("reuse-B-after-replay", resource: "defaultEnabledOff", expectedEnabled: false)
    }

    private func uiSample() -> [String: Bool] {
        [
            "trayExists": app.otherElements[AccessibilityIdentifiers.TabTray.tabsTray].exists,
            "customRegularExists": app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)1"].exists,
            "customPrivateExists": app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)0"].exists,
            "legacySelectorExists": app.segmentedControls[AccessibilityIdentifiers.TabTray.navBarSegmentedControl].exists,
            "legacyTitleExists": app.staticTexts["Open Tabs"].exists
        ]
    }

    // The disabled layout has a visible Open Tabs title. The segmented-control query
    // failed in calibration despite the correct UI and effective flag; keep it diagnostic only.
    // This experiment targets the recorded English iPhone configuration.
    private func matches(_ sample: [String: Bool], enabled: Bool) -> Bool {
        sample["trayExists"] == true && sample["customRegularExists"] == enabled &&
        sample["customPrivateExists"] == enabled && sample["legacyTitleExists"] == !enabled
    }

    private func waitForRequestedUI(enabled: Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in
            matches(uiSample(), enabled: enabled)
        }, object: nil)
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
    }

    private func runPhase(_ phase: String, resource: String?, expectedEnabled: Bool) async throws -> Bool {
        let requestedArguments = app.launchArguments
        app.launch()
        guard app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
            .waitForExistence(timeout: 15) else {
            XCTFail("Precondition: require an independently identified home screen")
            return false
        }
        app.buttons[AccessibilityIdentifiers.Toolbar.tabsButton].tap()
        let beforeWait = uiSample()
        let waited = waitForRequestedUI(enabled: expectedEnabled)
        let beforeProbe = uiSample()

        // Read the getters only after the app has built its tray. This probe does not repair
        // configuration, change flags, alter the UI, or reject missing input for the loader.
        let url = try XCTUnwrap(URL(string: "http://localhost:\(serverPort)/e02b/feature-state"))
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, "Probe must be reachable")
        let receipt = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let afterProbe = uiSample()
        let injected = receipt["injectedFeatureNames"] as? [String] ?? []
        let effectiveMatches = receipt["nimbusEnabled"] as? Bool == expectedEnabled &&
            receipt["providerEnabled"] as? Bool == expectedEnabled &&
            receipt["displayExperimentUI"] as? Bool == expectedEnabled
        let uiMatches = waited && matches(beforeProbe, enabled: expectedEnabled) &&
            matches(afterProbe, enabled: expectedEnabled)
        let resourceAccepted = resource == nil || injected.contains(feature)
        let evidence: [String: Any] = [
            "experiment": "E04-configuration-lifecycle-v1", "test": name, "phase": phase,
            "requestedResource": resource ?? "none", "requestedFeature": feature,
            "expectedEnabled": expectedEnabled, "requestedLaunchArguments": requestedArguments,
            "storedLaunchArguments": launchArguments, "instanceID": instanceID,
            "runnerPID": ProcessInfo.processInfo.processIdentifier,
            "priorLifecycle": Self.lifecycle, "initialArguments": initialArguments,
            "uiBeforeWait": beforeWait, "uiBeforeProbe": beforeProbe, "uiAfterProbe": afterProbe,
            "waitCompleted": waited, "receipt": receipt,
            "effectiveMatchesRequest": effectiveMatches, "uiMatchesRequest": uiMatches,
            "resourceAccepted": resourceAccepted,
            "contractHolds": effectiveMatches && uiMatches && resourceAccepted
        ]
        let evidenceData = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: evidenceData, uniformTypeIdentifier: "public.json")
        attachment.name = "E04-\(phase)-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        print("E04_EVIDENCE " + String(decoding: evidenceData, as: UTF8.self))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E04-\(phase)"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        // Capture after all measurements; diagnostic hierarchy is never reused for interaction.
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "E04-\(phase)-hierarchy.txt"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)

        XCTAssertEqual(receipt["loaderReturned"] as? Bool, true, "Loader must have returned")
        XCTAssertTrue(effectiveMatches && uiMatches && resourceAccepted,
                      "CONFIGURATION_REPLAY_CONTRACT_VIOLATION: \(phase); requested setting must be loaded and effective")
        return effectiveMatches && uiMatches && resourceAccepted
    }
}

// E05 records natural state/UI activity. No reload injection, action retry or settling sleep.
@MainActor
final class NaturalHomepageUpdateExperimentTests: FeatureFlaggedTestBase {
    private var boundaries: [[String: Any]] = []
    private var cycles: [[String: Any]] = []
    private var instrumented: Bool { !name.contains("ProbeDisabled") }

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = true
        app.launchEnvironment["E05_HOME_PROBE"] = instrumented ? "1" : "0"
    }

    func test01ProbeDisabledControl() async throws { try await exercise() }
    func test02NaturalHomepageA() async throws { try await exercise() }
    func test03NaturalHomepageB() async throws { try await exercise() }
    func test04NaturalHomepageC() async throws { try await exercise() }

    private func mark(_ name: String, cycle: Int) {
        boundaries.append(["name": name, "cycle": cycle, "testUptime": ProcessInfo.processInfo.systemUptime])
    }

    private func request(_ resource: String, cycle: Int) async throws -> [String: Any] {
        let url = try XCTUnwrap(URL(string: "http://localhost:\(serverPort)/e05/\(resource)"))
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let send = ProcessInfo.processInfo.systemUptime
        let (data, response) = try await URLSession.shared.data(for: request)
        let receive = ProcessInfo.processInfo.systemUptime
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let receipt = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        boundaries.append(["name": resource, "cycle": cycle, "testSend": send, "testReceive": receive,
                           "appUptime": receipt["appUptime"] ?? -1])
        return receipt
    }

    private func save(_ receipt: [String: Any]) throws {
        let evidence: [String: Any] = [
            "experiment": "E05-v1", "test": name, "instrumented": instrumented,
            "cycles": cycles, "boundaries": boundaries, "receipt": receipt,
            "launchArguments": app.launchArguments,
            "contractHolds": cycles.count == 3 && cycles.allSatisfy { $0["contractHolds"] as? Bool == true }
        ]
        let data = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "E05-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E05-final-home"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func exercise() async throws {
        // This is the same semantic address-field selector used by BrowserScreen.addressBar.
        let address = app.textFields[AccessibilityIdentifiers.Browser.AddressToolbar.searchTextField]
        let cancel = app.buttons[AccessibilityIdentifiers.Browser.UrlBar.cancelButton]
        let home = app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
        app.launch()
        guard home.waitForExistence(timeout: 15), address.waitForExistence(timeout: 10) else {
            if instrumented { try save(try await request("state", cycle: 0)) }
            XCTFail("E05_PRECONDITION: require homepage and address field")
            return
        }
        for cycle in 1...3 {
            if instrumented { _ = try await request("before-observation", cycle: cycle) }
            mark("observation.begin", cycle: cycle)
            let exists = address.exists
            let hittable = address.isHittable
            let frame = address.frame
            mark("observation.returned", cycle: cycle)
            if instrumented { _ = try await request("after-observation", cycle: cycle) }
            guard exists && hittable else {
                if instrumented { try save(try await request("state", cycle: cycle)) }
                XCTFail("E05_PRECONDITION: address field must be actionable")
                return
            }
            mark("action.begin", cycle: cycle)
            address.waitAndTap()
            mark("action.returned", cycle: cycle)
            if instrumented { _ = try await request("after-action", cycle: cycle) }
            let editArrived = cancel.waitForExistence(timeout: 5) && app.keyboards.firstMatch.exists
            let fieldPresent = address.exists
            if editArrived { cancel.waitAndTap() }
            let cancelGone = cancel.waitForNonExistence(timeout: 5)
            let homeReturned = home.waitForExistence(timeout: 5) && address.exists
            if instrumented { _ = try await request("after-cancel", cycle: cycle) }
            let valid = editArrived && fieldPresent && cancelGone && homeReturned
            cycles.append(["cycle": cycle, "existsBefore": exists, "hittableBefore": hittable,
                           "frameBefore": [frame.origin.x, frame.origin.y, frame.width, frame.height],
                           "editArrived": editArrived, "fieldPresent": fieldPresent,
                           "cancelGone": cancelGone, "homeReturned": homeReturned, "contractHolds": valid])
            if !valid { break }
        }
        let receipt = instrumented ? try await request("state", cycle: 4) : [:]
        try save(receipt)
        if instrumented { XCTAssertEqual(receipt["dropped"] as? Int, 0, "E05 journal must not truncate") }
        XCTAssertTrue(cycles.count == 3 && cycles.allSatisfy { $0["contractHolds"] as? Bool == true },
                      "E05_ACTION_OUTCOME_VIOLATION: require edit mode then return home on each first attempt")
    }
}
