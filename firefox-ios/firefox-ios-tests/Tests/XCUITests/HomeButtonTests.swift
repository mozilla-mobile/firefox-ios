// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

class HomeButtonTests: BaseTestCase {
    private var browserScreen: BrowserScreen!
    private var toolbarScreen: ToolbarScreen!
    private var settingScreen: SettingScreen!
    private var homePageScreen: HomePageScreen!

    override func setUp() async throws {
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        settingScreen = SettingScreen(app: app)
        homePageScreen = HomePageScreen(app: app)
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
        try await super.tearDown()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306925
    // Regression
    func testGoHome() throws {
        browserScreen.navigateToURL(path(forTestPage: TestPages.mozillaOrg))
        waitUntilPageLoad()
        toolbarScreen.tapOnNewTabButton()
        waitForTabsButton()
        if !iPad() {
            toolbarScreen.assertSearchButtonLabel("Search")
        }
        browserScreen.navigateToURL(path(forTestPage: TestPages.mozillaOrg))
        waitUntilPageLoad()
        toolbarScreen.assertNewTabButtonExists()

        XCUIDevice.shared.orientation = .landscapeRight
        toolbarScreen.tapOnNewTabButton()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306883
    // Regression
    func testSwitchHomepageKeyboardNotRaisedUp() throws {
        guard !iPad() else {
            throw XCTSkip("The navigation toolbar middle button cannot be configured on iPad")
        }
        toolbarScreen.openSettingsFromMenu()
        settingScreen.navigateToToolbarSettings()
        settingScreen.selectNavigationToolbarMiddleButton(.home)
        settingScreen.tapBackToSettings()
        settingScreen.closeSettingsWithDoneButton()

        // Open a new tab and load a web page
        browserScreen.navigateToURL("http://localhost:\(serverPort)/test-fixture/\(TestPages.findInPage)")
        waitUntilPageLoad()

        // Switch to Homepage by tapping the home button
        toolbarScreen.tapHomeButton()

        homePageScreen.assertHomepageIsDisplayed()
        validateHomePageAndKeyboardNotRaisedUp()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306881
    // Regression
    func testAppLaunchKeyboardNotRaisedUp() {
        toolbarScreen.assertSettingsButtonExists()
        validateHomePageAndKeyboardNotRaisedUp()
    }

    private func validateHomePageAndKeyboardNotRaisedUp() {
        // The home page is loaded. The keyboard is not raised up
        waitForTabsButton()
        browserScreen.assertAddressBarUnfocusedWithoutKeyboard()
    }
}
