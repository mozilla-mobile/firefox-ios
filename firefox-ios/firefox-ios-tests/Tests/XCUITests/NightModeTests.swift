// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
class NightModeTests: BaseTestCase {
    private var browserScreen: BrowserScreen!
    private var toolbarScreen: ToolbarScreen!
    private var mainMenuScreen: MainMenuScreen!
    private var settingScreen: SettingScreen!

    override func setUp() async throws {
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        mainMenuScreen = MainMenuScreen(app: app)
        settingScreen = SettingScreen(app: app)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3167643
    // Regression
    func testWebsiteDarkModeOption() {
        browserScreen.navigateToURLAndAssertExampleDomain(path(forTestPage: TestPages.exampleHTML))
        waitUntilPageLoad()
        browserScreen.assertWebContentIs(dark: false)

        openExpandedMainMenu()
        mainMenuScreen.assertWebsiteDarkModeIs(on: false)
        mainMenuScreen.tapWebsiteDarkMode()
        browserScreen.assertWebContentIs(dark: true)

        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.tapSettings()
        settingScreen.assertSettingsTableIsLight()
        settingScreen.closeSettingsWithDoneButton()

        openExpandedMainMenu()
        mainMenuScreen.assertWebsiteDarkModeIs(on: true)
        mainMenuScreen.tapWebsiteDarkMode()
        browserScreen.assertWebContentIs(dark: false)

        openExpandedMainMenu()
        mainMenuScreen.assertWebsiteDarkModeIs(on: false)
        mainMenuScreen.closeMenu()
    }

    private func openExpandedMainMenu() {
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.expandMenuIfNeeded()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307056
    func testNightModeUI() {
        // Go to a webpage, and select night mode on and off, check it's applied or not
        browserScreen.navigateToURL(path(forTestPage: TestPages.exampleHTML))
        waitUntilPageLoad()
        browserScreen.assertWebContentIs(dark: false)
        // turn on the night mode
        openExpandedMainMenu()
        mainMenuScreen.tapWebsiteDarkMode()
        browserScreen.assertWebContentIs(dark: true)
        // checking night mode is on, then turn it off
        openExpandedMainMenu()
        mainMenuScreen.assertWebsiteDarkModeIs(on: true)
        mainMenuScreen.tapWebsiteDarkMode()
        browserScreen.assertWebContentIs(dark: false)
        // checking night mode is off
        openExpandedMainMenu()
        mainMenuScreen.assertWebsiteDarkModeIs(on: false)
    }
}
