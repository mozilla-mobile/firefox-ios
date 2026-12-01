// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

let url1 = "example.com"
let url2 = path(forTestPage: TestPages.mozillaOrg)
let url3 = path(forTestPage: TestPages.exampleHTML)
let urlIndexedDB = path(forTestPage: "test-indexeddb-private.html")

let url1And3Label = TestLabels.exampleDomain
let url2Label = "Mozilla - Internet for people, not profit (US)"
let url3Label = "Internet for people, not profit — Mozilla"
let url4Label = "Form Autofill Demo: Basic @autocomplete"

class PrivateBrowsingTest: BaseTestCase {
    typealias HistoryPanelA11y = AccessibilityIdentifiers.LibraryPanels.HistoryPanel
    private var settingScreen: SettingScreen!
    private var tabTray: TabTrayScreen!
    private var browserScreen: BrowserScreen!
    private var homePageScreen: HomePageScreen!
    private var contextMenuScreen: ContextMenuScreen!
    private var toolbarScreen: ToolbarScreen!
    private var springboardScreen: SpringboardScreen!

    override func setUp() async throws {
        // Tabs are only saved once a restore has run, so the force close tests need session restore
        // from the very first launch, not just from the relaunch.
        launchArguments.append(LaunchArguments.EnableSessionRestore)
        try await super.setUp()
        settingScreen = SettingScreen(app: app)
        tabTray = TabTrayScreen(app: app)
        browserScreen = BrowserScreen(app: app)
        homePageScreen = HomePageScreen(app: app)
        contextMenuScreen = ContextMenuScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        springboardScreen = SpringboardScreen()
    }

    /// The force close tests launch the app themselves, straight into Settings through a deeplink.
    override func setUpApp() {
        if name.contains("testMultipleTabsPrivateBrowsingClose") {
            setUpAppWithoutLaunching()
        } else {
            super.setUpApp()
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307004
    // Regression
    func testPrivateTabDoesNotTrackHistory() {
        navigator.openURL(url1)
        waitForTabsButton()
        navigator.nowAt(NewTabScreen)
        // Go to History screen
        navigator.goto(LibraryPanel_History)
        waitForElementsToExist(
            [
                app.tables[HistoryPanelA11y.tableView],
                app.tables[HistoryPanelA11y.tableView].staticTexts[url1And3Label]
            ]
        )
        // History without counting Clear Recent History and Recently Closed
        let history = app.tables[HistoryPanelA11y.tableView].cells.count - 1

        XCTAssertEqual(history, 1, "History entries in regular browsing do not match")

        // Go to Private browsing to open a website and check if it appears on History
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)

        if userState.isPrivate {
            app.buttons[AccessibilityIdentifiers.TabTray.newTabButton].waitAndTap()
            navigator.nowAt(BrowserTab)
        }
        navigator.openURL(url2)
        mozWaitForValueContains(app.textFields[AccessibilityIdentifiers.Browser.AddressToolbar.searchTextField],
                                value: "localhost")
        navigator.goto(LibraryPanel_History)
        waitForElementsToExist(
            [
            app.tables[HistoryPanelA11y.tableView],
            app.tables[HistoryPanelA11y.tableView].staticTexts[url1And3Label]
            ]
        )
        mozWaitForElementToNotExist(app.tables[HistoryPanelA11y.tableView].staticTexts[url2Label])

        // Open one tab in private browsing and check the total number of tabs
        let privateHistory = app.tables[HistoryPanelA11y.tableView].cells.count - 1
        XCTAssertEqual(privateHistory, 1, "History entries in private browsing do not match")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307005
    func testTabCountShowsOnlyNormalOrPrivateTabCount() {
        // Open two tabs in normal browsing and check the number of tabs open
        navigator.openURL(url2)
        waitUntilPageLoad()
        navigator.performAction(Action.OpenNewTabFromTabTray)
        waitForTabsButton()
        navigator.goto(TabTray)
        mozWaitForElementToExist(app.otherElements[tabsTray])
        mozWaitForElementToExist(app.cells.elementContainingText(url3Label))
        let numTabs = app.otherElements[tabsTray].cells.count
        XCTAssertEqual(numTabs, 2, "The number of regular tabs is not correct")

        // Open one tab in private browsing and check the total number of tabs
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)

        if userState.isPrivate {
            app.buttons[AccessibilityIdentifiers.TabTray.newTabButton].waitAndTap()
            navigator.nowAt(BrowserTab)
        }
        navigator.goto(URLBarOpen)
        waitUntilPageLoad()
        navigator.openURL(url3)
        let url = app.textFields[AccessibilityIdentifiers.Browser.AddressToolbar.searchTextField]
        mozWaitForValueContains(url, value: "localhost")
        navigator.nowAt(NewTabScreen)
        waitForTabsButton()
        navigator.goto(TabTray)
        mozWaitForElementToExist(app.cells.elementContainingText(url1And3Label))
        let numPrivTabs = app.otherElements[tabsTray].cells.count
        XCTAssertEqual(numPrivTabs, 1, "The number of private tabs is not correct")
        // Go back to regular mode and check the total number of tabs
        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentRegularMode)

        mozWaitForElementToExist(app.otherElements[tabsTray])
        mozWaitForElementToExist(app.cells.elementContainingText(url3Label))
        let numRegularTabs = app.otherElements[tabsTray].cells.count
        XCTAssertEqual(numRegularTabs, 2, "The number of regular tabs is not correct")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307006
    func testClosePrivateTabsOptionClosesPrivateTabs() {
        //  Open a Private tab
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        if userState.isPrivate {
            app.buttons[AccessibilityIdentifiers.TabTray.newTabButton].waitAndTap()
            navigator.nowAt(BrowserTab)
        }
        navigator.openURL(url2)
        waitUntilPageLoad()
        waitForTabsButton()

        // Go back to regular browser
        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentRegularMode)
        app.otherElements[tabsTray].cells.firstMatch.waitAndTap()
        navigator.nowAt(BrowserTab)
        waitForTabsButton()
        navigator.goto(TabTray)

        // Go back to private browsing and check that the tab has been closed
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        mozWaitForElementToExist(app.otherElements[tabsTray])
        checkOpenTabsBeforeClosingPrivateMode()
    }

    /* Loads a page that checks if an db file exists already. It uses indexedDB on both the main document,
     and in a web worker. The loaded page has two staticTexts that get set when the db is correctly
     created (because the db didn't exist in the cache)
     https://bugzilla.mozilla.org/show_bug.cgi?id=1646756
     */
    // https://mozilla.testrail.io/index.php?/cases/view/2307011
    func testClearIndexedDB() {
        // FXIOS-8672: "Close Private Tabs" has been removed from the settings.

        func checkIndexedDBIsCreated() {
            if userState.isPrivate {
                app.buttons[AccessibilityIdentifiers.TabTray.newTabButton].waitAndTap()
                navigator.nowAt(BrowserTab)
            }
            navigator.openURL(urlIndexedDB)
            waitUntilPageLoad()
            waitForElementsToExist(
                [
                    app.webViews.staticTexts["DB_CREATED_PAGE"],
                    app.webViews.staticTexts["DB_CREATED_WORKER"]
                ]
            )
        }

        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        checkIndexedDBIsCreated()

        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentRegularMode)
        // FXIOS-8672: "Close Private Tabs" has been removed from the settings.
        // checkIndexedDBIsCreated()

        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        // FXIOS-8672: "Close Private Tabs" has been removed from the settings.
        // checkIndexedDBIsCreated()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307007
    // Regression
    func testPrivateBrowserPanelView() {
        navigator.nowAt(NewTabScreen)
        // If no private tabs are open, there should be a initial screen with label Private Browsing
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)

        let numPrivTabsFirstTime = app.otherElements[tabsTray].cells.count
        XCTAssertEqual(
            numPrivTabsFirstTime,
            0,
            "The number of tabs is not correct, there should not be any private tab yet"
        )

        // If a private tab is open Private Browsing screen is not shown anymore

        if userState.isPrivate {
            app.buttons[AccessibilityIdentifiers.TabTray.newTabButton].waitAndTap()
            navigator.nowAt(BrowserTab)
        }
        navigator.openURL(path(forTestPage: TestPages.mozillaOrg))
        // Wait until the page loads and go to regular browser
        waitUntilPageLoad()
        waitForTabsButton()
        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)

        // Go back to private browsing
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)

        navigator.nowAt(TabTray)
        let numPrivTabsOpen = app.otherElements[tabsTray].cells.count
        XCTAssertEqual(numPrivTabsOpen, 1, "The number of private tabs is not correct")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3168523
    // Regression
    func testLeaveNoTracesMessageIsDisplayed() {
        // Step 1: private browsing mode is displayed
        enterPrivateBrowsingMode()

        // Step 2: the homepage card shows the "Leave no traces on this device" message
        browserScreen.assertPrivateModeMessageCardExists(verifyingCopy: true)

        // Step 3: the message survives a rotation to landscape
        settingScreen.rotateDevice(to: .landscapeLeft)
        waitForRotation(to: .landscapeLeft)
        browserScreen.assertPrivateModeMessageCardExists(verifyingCopy: true)
        // Taps sent before the rotation settles resolve against the landscape frame and miss
        settingScreen.rotateDevice(to: .portrait)
        waitForRotation(to: .portrait)
        waitForTabsButtonHittable()

        // Step 4: it survives leaving and re-entering private browsing
        leaveAndReenterPrivateBrowsingMode()
        browserScreen.assertPrivateModeMessageCardExists(verifyingCopy: true)

        // Step 5: it survives an interrupt that backgrounds and resumes the app
        restartInBackground()
        browserScreen.assertPrivateModeMessageCardExists(verifyingCopy: true)

        // Step 6: it survives closing and re-opening the app. The relaunch lands in regular
        // browsing, so private browsing is entered again before observing the message
        forceCloseAndRelaunchApp()
        waitForTabsButtonHittable()
        enterPrivateBrowsingMode()
        browserScreen.assertPrivateModeMessageCardExists(verifyingCopy: true)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3168524
    // Regression
    func testWhoMightSeeMyActivityLink() {
        let toolbarScreen = ToolbarScreen(app: app)

        // Step 1: private browsing mode is displayed
        enterPrivateBrowsingMode()

        // Step 2: the "Leave no traces on this device" card is shown on the homepage
        browserScreen.assertPrivateModeMessageCardExists()

        // Step 3: the link opens the common myths support page in a new private tab
        browserScreen.tapPrivateModeActivityLink()
        waitUntilPageLoad()
        browserScreen.assertAddressBarContains(value: "support.mozilla.org")
        toolbarScreen.assertTabsButtonValue(expectedCount: "2")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3168528
    // Regression
    func testPrivateTabCounterIsUpdated() {
        let toolbarScreen = ToolbarScreen(app: app)

        // Step 1: private browsing mode is displayed
        enterPrivateBrowsingMode()

        // Step 2: the search is performed
        browserScreen.tapOnAddressBar()
        browserScreen.typeOnSearchBar(text: "mozilla\r")
        waitUntilPageLoad()
        waitForTabsButton()

        // Step 3: the counter displays the single open private tab
        toolbarScreen.assertTabsButtonValue(expectedCount: "1")

        // Steps 4 and 5: the counter increments for every new private tab
        for expectedCount in ["2", "3", "4"] {
            navigator.performAction(Action.OpenNewTabFromTabTray)
            navigator.nowAt(BrowserTab)
            waitForTabsButton()
            toolbarScreen.assertTabsButtonValue(expectedCount: expectedCount)
        }

        // Step 6: the counter is updated after closing private tabs
        navigator.goto(TabTray)
        tabTray.closeFirstTab()
        tabTray.closeFirstTab()
        tabTray.tapDoneButton()
        navigator.nowAt(BrowserTab)
        waitForTabsButton()
        toolbarScreen.assertTabsButtonValue(expectedCount: "2")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3168534
    // Regression
    func testDeeplinkOpensInPrivateBrowsing() {
        guard #available(iOS 16.4, *) else { return }

        // Precondition: private browsing with a website already open
        enterPrivateBrowsingMode()
        navigator.openURL(path(forTestPage: TestPages.mozillaBook))
        waitUntilPageLoad()

        // Step 1: a deeplink from outside Firefox opens its website in a new tab. Links tapped inside a
        // private tab never leave the web view, so the deeplink has to come from the system
        let exampleDeeplink = Deeplink.openURL(path(forTestPage: TestPages.exampleHTML), isPrivate: nil)
        springboardScreen.openDeeplinkFromOutsideApp(deeplinkURL(exampleDeeplink))
        navigator.nowAt(BrowserTab)
        waitUntilPageLoad()
        browserScreen.assertExampleDomainPageDisplayed()
        toolbarScreen.assertTabsButtonValue(expectedCount: "2")

        // The deeplink carries no private parameter, so it must reuse the private browsing mode: its tab
        // shares the panel with the page only ever opened in private, while regular browsing has just one tab
        navigator.goto(TabTray)
        tabTray.assertCellExists(named: TestLabels.mozillaBook)
        tabTray.assertCellExists(named: TestLabels.exampleDomain)
        tabTray.assertTabCount(2)

        // Step 2: the first opened website is still displayed in private browsing
        tabTray.tapOnCell(named: TestLabels.mozillaBook)
        navigator.nowAt(BrowserTab)
        browserScreen.assertBookOfMozillaPageDisplayed()
        toolbarScreen.assertTabsButtonValue(expectedCount: "2")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307012
    // Smoketest
    func testLongPressLinkOptionsPrivateMode() {
        enterPrivateBrowsingMode()
        navigator.openURL(path(forTestPage: TestPages.exampleHTML))
        mozWaitForElementToExist(app.webViews.links[website_2["link"]!])
        browserScreen.longPressLink(named: website_2["link"]!)
        browserScreen.waitForLinkPreview(named: website_2["moreLinkLongPressUrl"]!)

        contextMenuScreen.assertPrivateModeOptionsVisible()
    }

    // Smoketest
    // https://mozilla.testrail.io/index.php?/cases/view/3168541
    func testMultipleTabsPrivateBrowsingCloseEnabled() {
        openMultipleTabsInPrivateModeAndForceRestart()
        // None of the previously opened tabs are displayed
        browserScreen.assertPrivateBrowsingLabelExist()
    }

    // Smoketest
    // https://mozilla.testrail.io/index.php?/cases/view/3168545
    func testMultipleTabsPrivateBrowsingCloseDisabled() {
        openMultipleTabsInPrivateModeAndForceRestart(isClosePrivateTabEnabled: false)
        // All of the previously opened tabs are displayed
        tabTray.assertTabCount(2)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3168540
    // Regression
    func testForceCloseDuringPrivateBrowsingSession() {
        browseInPrivateModeAndForceCloseApp(isClosePrivateTabEnabled: true)
        // The previously opened private browsing tabs are not displayed
        browserScreen.assertPrivateBrowsingLabelExist()

        // Repeat the steps from above but with Close Private Tabs disabled
        tabTray.switchToRegularBrowsing()
        tabTray.tapDoneButton()
        browseInPrivateModeAndForceCloseApp(isClosePrivateTabEnabled: false)
        // The previously opened private browsing tabs are displayed. The page a restored tab was left
        // on is not asserted on, as its reload can beat the fixture server and land on an error page.
        tabTray.assertTabCount(2)
        tabTray.tapTabAtIndex(index: 0)
        waitUntilPageLoad()
        toolbarScreen.tapBackButton()
        waitUntilPageLoad()
        browserScreen.assertWebPageText(with: TestLabels.exampleDomain)
    }

    private func browseInPrivateModeAndForceCloseApp(isClosePrivateTabEnabled: Bool) {
        navigator.nowAt(NewTabScreen)
        navigator.goto(SettingsScreen)
        if isClosePrivateTabEnabled {
            settingScreen.enableClosePrivateTabs()
        } else {
            settingScreen.disableClosePrivateTabs()
        }
        // Browse several websites, one per tab. The first tab browses onwards to a second website so
        // the private session also has back history to restore.
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        openNewTabAndLoadURL(URL: path(forTestPage: TestPages.exampleHTML))
        navigator.nowAt(BrowserTab)
        navigator.openURL(path(forTestPage: TestPages.mozillaOrg))
        mozWaitForElementToExist(app.webViews.firstMatch)
        openNewTabAndLoadURL(URL: path(forTestPage: TestPages.mozillaBook))
        waitForTabsButton()
        // Force close Firefox while the private session is still open, then re-open it
        forceCloseAndRelaunchApp()
        toolbarScreen.assertTabsButtonExists()
        toolbarScreen.tapOnTabsButton()
        tabTray.switchToPrivateBrowsing()
    }

    private func openMultipleTabsInPrivateModeAndForceRestart(isClosePrivateTabEnabled: Bool = true) {
        launchIntoSettings()
        if isClosePrivateTabEnabled {
            settingScreen.enableClosePrivateTabs()
        } else {
            settingScreen.disableClosePrivateTabs()
        }
        // Go to Private mode and open multiple tabs with different websites
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        openNewTabAndLoadURL(URL: urlExample)
        openNewTabAndLoadURL(URL: path(forTestPage: url_2["url"]!))
        waitForTabsButton()
        navigator.goto(TabTray)
        // The multiple tabs with different websites are correctly displayed
        tabTray.assertTabCount(2)
        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentRegularMode)
        navigator.goto(NewTabScreen)
        // Force close and reopen Firefox
        restartInBackground()
        navigator.nowAt(NewTabScreen)
        homePageScreen.assertTabsButtonExists()
        homePageScreen.waitUntilTabsButtonHittable()
        navigator.goto(TabTray)
        navigator.nowAt(TabTray)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
    }

    private func openNewTabAndLoadURL(URL: String) {
        navigator.performAction(Action.OpenNewTabFromTabTray)
        navigator.nowAt(BrowserTab)
        navigator.openURL(URL)
        mozWaitForElementToExist(app.webViews.firstMatch)
    }
}

fileprivate extension BaseTestCase {
    /// Switches to private browsing and lands on a fresh private tab, the starting point every
    /// private browsing test shares.
    func enterPrivateBrowsingMode() {
        navigator.nowAt(NewTabScreen)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.performAction(Action.OpenNewTabFromTabTray)
        navigator.nowAt(BrowserTab)
    }

    /// Switches to regular browsing and back, returning to the private tab that was left open.
    func leaveAndReenterPrivateBrowsingMode() {
        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.nowAt(TabTray)
        TabTrayScreen(app: app).tapDoneButton()
        navigator.nowAt(BrowserTab)
    }

    func checkOpenTabsBeforeClosingPrivateMode() {
        let numPrivTabs = app.otherElements[tabsTray].cells.count
        XCTAssertEqual(
            numPrivTabs,
            0,
            "The private tab should have been closed"
        )
    }

    func enableClosePrivateBrowsingOptionWhenLeaving() {
        navigator.goto(SettingsScreen)
        let settingsTableView = app.tables[AccessibilityIdentifiers.Settings.tableViewController]

        while settingsTableView.staticTexts["Close Private Tabs"].isHittable == false {
            settingsTableView.swipeUp()
        }
        let closePrivateTabsSwitch = settingsTableView.switches["ClosePrivateTabs"]
        closePrivateTabsSwitch.waitAndTap()
    }
}

class PrivateBrowsingTestIphone: BaseTestCase {
    override func setUp() async throws {
        specificForPlatform = .phone
        if !iPad() {
            try await super.setUp()
        }
    }

    /// The test launches the app itself, with its first page already open in private mode through a deeplink.
    override func setUpApp() {
        setUpAppWithoutLaunching()
    }

    // This test is disabled for iPad because the toast menu is not shown there
    // https://mozilla.testrail.io/index.php?/cases/view/2307013
    // Smoketest
    func testSwitchBetweenPrivateTabsToastButton() {
        if skipPlatform { return }

        let browserScreen = BrowserScreen(app: app)
        let contextMenuScreen = ContextMenuScreen(app: app)
        let toolbarScreen = ToolbarScreen(app: app)

        // Go to Private mode
        launchOpening(urlExample, isPrivate: true)
        browserScreen.longPressFirstLink()
        contextMenuScreen.openInNewPrivateTabAndSwitch()

        // Check that the tab has changed
        waitUntilPageLoad()
        browserScreen.assertReservedTLDNamesLinkExist()
        toolbarScreen.assertTabsButtonValue(expectedCount: "2")
    }
}

class PrivateBrowsingTestIpad: IpadOnlyTestCase {
    typealias HistoryPanelA11y = AccessibilityIdentifiers.LibraryPanels.HistoryPanel

    // This test is only enabled for iPad. Shortcut does not exists on iPhone
    // https://mozilla.testrail.io/index.php?/cases/view/2307008
    // Regression
    func testClosePrivateTabsOptionClosesPrivateTabsShortCutiPad() {
        if skipPlatform { return }
        waitForTabsButton()
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        navigator.openURL(url2)
        mozWaitForElementToExist(app.buttons[AccessibilityIdentifiers.Toolbar.settingsMenuButton])

        // Leave PM by tapping on PM shourt cut
        navigator.toggleOff(userState.isPrivate, withAction: Action.TogglePrivateModeFromTabBarHomePanel)
        waitForTabsButton()
        navigator.nowAt(BrowserTab)
        waitForTabsButton()
        navigator.goto(TabTray)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        checkOpenTabsBeforeClosingPrivateMode()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307009
    func testiPadDirectAccessPrivateMode() {
        if skipPlatform { return }
        waitForTabsButton()
        navigator.toggleOn(userState.isPrivate, withAction: Action.TogglePrivateModeFromTabBarHomePanel)

        // A Tab opens directly in HomePanels view
        XCTAssertFalse(app.staticTexts["Private Browsing"].exists, "Private Browsing screen is not shown")

        // Open website and check it does not appear under history once going back to regular mode
        navigator.openURL("http://example.com")
        waitUntilPageLoad()
        // This action to enable private mode is defined on HomePanel Screen that is why we need to open
        // a new tab and be sure we are on that screen to use the correct action
        navigator.goto(NewTabScreen)

        navigator.toggleOff(userState.isPrivate, withAction: Action.TogglePrivateModeFromTabBarHomePanel)
        navigator.nowAt(NewTabScreen)
        navigator.goto(LibraryPanel_History)
        mozWaitForElementToExist(app.tables[HistoryPanelA11y.tableView])
        // History without counting Clear Recent History, Recently Closed
        let history = app.tables[HistoryPanelA11y.tableView].cells.count - 1
        XCTAssertEqual(history, 0, "History list should be empty")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307010
    func testiPadDirectAccessPrivateModeBrowserTab() {
        if skipPlatform { return }
        navigator.openURL("https://mozilla.github.io/form-fill-examples/basic.html")
        waitUntilPageLoad()
        navigator.toggleOn(userState.isPrivate, withAction: Action.TogglePrivateModeFromTabBarBrowserTab)

        // A Tab opens directly in HomePanels view
        XCTAssertFalse(app.staticTexts["Private Browsing"].exists, "Private Browsing screen is not shown")

        // Open website and check it does not appear under history once going back to regular mode
        navigator.openURL("http://example.com")
        waitUntilPageLoad()
        navigator.toggleOff(userState.isPrivate, withAction: Action.TogglePrivateModeFromTabBarBrowserTab)
        navigator.goto(LibraryPanel_History)
        mozWaitForElementToExist(app.tables[HistoryPanelA11y.tableView])
        // History without counting Clear Recent History, Recently Closed
        let history = app.tables[HistoryPanelA11y.tableView].cells.count - 1
        XCTAssertEqual(history, 1, "There should be one entry in History")
        let savedToHistory = app.tables[HistoryPanelA11y.tableView]
            .cells.element(boundBy: 1)
            .staticTexts.element(boundBy: 1)
        mozWaitForElementToExist(savedToHistory)
        XCTAssertNotNil(savedToHistory.label.range(of: url4Label))
    }
}

// E02a: observe selected app mode separately from MappaMundi's Boolean model.
// App and graph registrations are unchanged. Only the explicitly named stale-model
// case injects a fault. Deferred contract assertions preserve the full replay trace.
@MainActor
final class ModeStateExperimentTests: BaseTestCase {
    private var observations: [[String: Any]] = []
    private var violations: [String] = []

    private var regularSelector: XCUIElement {
        app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)1"]
    }
    private var privateSelector: XCUIElement {
        app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)0"]
    }
    private var tray: XCUIElement { app.otherElements[AccessibilityIdentifiers.TabTray.tabsTray] }

    override func setUp() async throws {
        // Match PrivateBrowsingTest's setup, including session restore.
        launchArguments.append(LaunchArguments.EnableSessionRestore)
        try await super.setUp()
        XCTAssertFalse(iPad(), "E02a controls are defined for the iPhone custom mode selector")
    }

    func testControlRegularPrivateRegular() throws {
        try establishRegularTray()
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        let enteredPrivate = try observe("select-private", requestedPrivate: true, expectedTabs: 0)
        XCTAssertTrue(enteredPrivate, "Positive control must establish private mode")
        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentRegularMode)
        _ = try observe("select-regular", requestedPrivate: false, expectedTabs: 1)
        try finish()
    }

    func testRepeatedPrivateSelection() throws {
        try establishRegularTray()
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        XCTAssertTrue(try observe("select-private", requestedPrivate: true, expectedTabs: 0))
        // Exercise the existing registration directly, without forging model state.
        navigator.performAction(Action.ToggleExperimentPrivateMode)
        _ = try observe("select-private-again", requestedPrivate: true, expectedTabs: 0)
        try finish()
    }

    func testExistingPrivatePanelSequenceWithModeOracle() throws {
        let home = app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        navigator.nowAt(NewTabScreen)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        XCTAssertTrue(try observe("initial-private", requestedPrivate: true, expectedTabs: 0))
        XCTAssertEqual(tray.cells.count, 0, "Original initial tab-count assertion")
        if userState.isPrivate {
            app.buttons[AccessibilityIdentifiers.TabTray.newTabButton].waitAndTap()
            navigator.nowAt(BrowserTab)
        }
        navigator.openURL(path(forTestPage: TestPages.mozillaOrg))
        waitUntilPageLoad()
        waitForTabsButton()
        // Exact action used by testPrivateBrowserPanelView to 'go to regular browser'.
        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        _ = try observe("existing-toggle-off-private-selector", requestedPrivate: false, expectedTabs: 1)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        _ = try observe("existing-toggle-on-private-selector", requestedPrivate: true, expectedTabs: 1)
        navigator.nowAt(TabTray)
        XCTAssertEqual(tray.cells.count, 1, "Original final tab-count assertion")
        try finish()
    }

    func testInjectedStaleModelSkipsModeSetup() throws {
        try establishRegularTray()
        // Deliberate negative control: this does not establish a natural stale-state frequency.
        userState.isPrivate = true
        navigator.synchronizeWithUserState()
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        _ = try observe("injected-private-model-then-toggle-on", requestedPrivate: true, expectedTabs: 0)
        try finish()
    }

    private func establishRegularTray() throws {
        XCTAssertTrue(app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
            .waitForExistence(timeout: 10))
        navigator.nowAt(NewTabScreen)
        navigator.goto(TabTray)
        // Initial tray creation exposes neither selector as selected on this build.
        // Establish regular mode with a real direct tap before validating the oracle.
        // This does not invoke the graph's inversion recorder or alter its Boolean.
        XCTAssertTrue(regularSelector.waitForExistence(timeout: 10))
        regularSelector.tap()
        XCTAssertTrue(try observe("baseline-regular", requestedPrivate: false, expectedTabs: 1),
                      "Precondition: actual regular tray and model must agree")
    }

    private func sample() -> [String: Any] {
        let regularExists = regularSelector.exists
        let privateExists = privateSelector.exists
        let trayExists = tray.exists
        return [
            "regularExists": regularExists,
            "privateExists": privateExists,
            "regularSelected": regularExists && regularSelector.isSelected,
            "privateSelected": privateExists && privateSelector.isSelected,
            "trayExists": trayExists,
            "tabCount": trayExists ? tray.cells.count : -1,
            "privateEmptyLearnMoreExists": app.buttons[AccessibilityIdentifiers.TabTray.learnMoreButton].exists,
            "modelIsPrivate": userState.isPrivate,
            "graphState": navigator.screenState
        ]
    }

    private func matches(_ state: [String: Any], requestedPrivate: Bool, expectedTabs: Int) -> Bool {
        state["trayExists"] as? Bool == true &&
        state["privateSelected"] as? Bool == requestedPrivate &&
        state["regularSelected"] as? Bool == !requestedPrivate &&
        state["tabCount"] as? Int == expectedTabs
    }

    @discardableResult
    private func observe(_ step: String, requestedPrivate: Bool, expectedTabs: Int) throws -> Bool {
        let atReturn = sample()
        let start = ProcessInfo.processInfo.systemUptime
        // One predicate requires the signals together; it is still sequential AX sampling,
        // not an atomic snapshot or proof of the browser's underlying privacy guarantees.
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in
            matches(sample(), requestedPrivate: requestedPrivate, expectedTabs: expectedTabs)
        }, object: nil)
        let result = XCTWaiter.wait(for: [expectation], timeout: 5)
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        let afterWait = sample()
        let appMatches = result == .completed && matches(afterWait, requestedPrivate: requestedPrivate,
                                                        expectedTabs: expectedTabs)
        let modelMatches = userState.isPrivate == requestedPrivate
        let contractHolds = appMatches && modelMatches
        let evidence: [String: Any] = [
            "step": step, "requestedPrivate": requestedPrivate, "expectedTabs": expectedTabs,
            "atReturn": atReturn, "afterWait": afterWait, "waitCompleted": result == .completed,
            "observationElapsedMs": elapsed, "appMatchesRequest": appMatches,
            "modelMatchesRequest": modelMatches, "contractHolds": contractHolds
        ]
        observations.append(evidence)
        if !contractHolds { violations.append(step) }
        try attachJSON(evidence, named: "E02a-\(step).json")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E02a-\(step)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        return contractHolds
    }

    private func finish() throws {
        try attachJSON([
            "experiment": "E02a-mode-state-v2", "test": name,
            "injectedModelFault": name.contains("InjectedStaleModel"),
            "observations": observations, "violations": violations,
            "os": ProcessInfo.processInfo.operatingSystemVersionString
        ], named: "E02a-evidence.json")
        XCTAssertTrue(violations.isEmpty, "MODE_CONTRACT_VIOLATION: \(violations.joined(separator: ", "))")
    }

    private func attachJSON(_ object: [String: Any], named name: String) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        print("E02A_EVIDENCE " + String(decoding: data, as: UTF8.self))
    }
}
