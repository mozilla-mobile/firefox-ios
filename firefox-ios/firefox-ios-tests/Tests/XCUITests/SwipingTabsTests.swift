// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import XCTest

class SwipingTabsTests: BaseTestCase {
    var browserScreen: BrowserScreen!
    var toolbarScreen: ToolbarScreen!
    var settingScreen: SettingScreen!
    var tabTrayScreen: TabTrayScreen!

    /// This test launches the app itself, with its first page already open through a deeplink.
    override func setUpApp() {
        if name.contains("testToolbarIndicatorsForOpenedTabs") {
            setUpAppWithoutLaunching()
        } else {
            super.setUpApp()
        }
    }

    override func setUp() async throws {
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        settingScreen = SettingScreen(app: app)
        tabTrayScreen = TabTrayScreen(app: app)
    }

    override func tearDown() async throws {
        // Rotating with the app still up makes SpringBoard relaunch it once the rotation ends
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
        try await super.tearDown()
    }

    let mozillaValue = "mozilla.org"
    let localhostValue = "localhost"
    let searchValue = "Search or enter address"

    // https://mozilla.testrail.io/index.php?/cases/view/3167438
    func testSwipeToSwitchTabs_swipingTabsExperimentOn() throws {
        guard !iPad() else {
            throw XCTSkip("Swiping tabs is not available for iPad")
        }
        toolbarScreen.openSettingsFromMenu()
        settingScreen.setAddressBarPosition(atTop: false)
        waitForTabsButton()
        toolbarScreen.openNewTabFromTabTray()
        browserScreen.openURL(path(forTestPage: url_2["url"]!))
        waitUntilPageLoad()
        waitForTabsButton()
        toolbarScreen.openNewTabFromTabTray()
        browserScreen.openURL(websiteUrl1)
        waitUntilPageLoad()
        browserScreen.assertAddressBarContains(value: mozillaValue)
        browserScreen.swipeToAndValidateAddressBarValue(swipeRight: true, localhostValue)
        browserScreen.swipeToAndValidateAddressBarValue(swipeRight: true, searchValue)
        browserScreen.swipeToAndValidateAddressBarValue(swipeRight: false, localhostValue)
        browserScreen.swipeToAndValidateAddressBarValue(swipeRight: false, mozillaValue)
        browserScreen.swipeToAndValidateAddressBarValue(swipeRight: false, searchValue)
        XCUIDevice.shared.orientation = .landscapeLeft
        waitForRotation(to: .landscapeLeft)
        browserScreen.swipeToAndValidateAddressBarValue(swipeRight: true, searchValue)
        browserScreen.swipeToAndValidateAddressBarValue(swipeRight: false, searchValue)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3167398
    // Regression
    func testToolbarIndicatorsForOpenedTabs() throws {
        guard !iPad() else {
            throw XCTSkip("Swiping tabs is not available for iPad")
        }
        let tabs = [
            (page: TestPages.exampleHTML, title: TestLabels.exampleDomain, text: TestLabels.exampleDomain),
            (page: TestPages.mozillaOrg, title: url_2["bookmarkLabel"]!, text: "Internet for people, not profit"),
            (page: TestPages.mozillaBook, title: TestLabels.mozillaBook, text: TestLabels.mozillaBook)
        ]

        // Open three tabs, keeping only the test pages
        launchOpening(path(forTestPage: tabs[0].page))
        toolbarScreen.openTabTray()
        tabTrayScreen.closeTab(title: homeTabName)
        tabTrayScreen.tapOnCell(named: tabs[0].title)
        for tab in tabs.dropFirst() {
            toolbarScreen.openNewTabFromTabTray()
            browserScreen.openURL(path(forTestPage: tab.page))
            waitUntilPageLoad()
        }

        // With the default bottom toolbar, the middle tab shows both neighbouring address bars
        toolbarScreen.openTabTray()
        tabTrayScreen.tapOnCell(named: tabs[1].title)
        browserScreen.assertTabSwipeIndicators(previous: true, next: true)

        toolbarScreen.openSettingsFromMenu()
        settingScreen.setAddressBarPosition(atTop: true)

        // The tabs keep the order they were opened in
        toolbarScreen.openTabTray()
        tabTrayScreen.assertTabTitles(inOrder: tabs.map(\.title))

        // No tab shows a neighbouring address bar with the top toolbar
        for (index, tab) in tabs.enumerated() {
            if index > 0 {
                toolbarScreen.openTabTray()
            }
            tabTrayScreen.tapOnCell(named: tab.title)
            browserScreen.assertWebViewShowsText(containing: tab.text)
            browserScreen.assertTabSwipeIndicators(previous: false, next: false)
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4136035
    // [Config] nav:bottombar
    // Regression
    func testSwipeUpOnAddressBarOpensTabTray() throws {
        guard !iPad() else {
            throw XCTSkip("The bottom address bar is not available for iPad")
        }
        toolbarScreen.openSettingsFromMenu()
        settingScreen.setAddressBarPosition(atTop: false)
        waitForTabsButton()

        assertSwipeUpOpensTabTrayOnHomepageAndWebsite()

        tabTrayScreen.switchToPrivateBrowsing()
        tabTrayScreen.tapOnNewTabButton()
        waitForTabsButton()

        assertSwipeUpOpensTabTrayOnHomepageAndWebsite()
    }

    // MARK: - Helpers

    /// Starts on a homepage and leaves the tab tray open.
    private func assertSwipeUpOpensTabTrayOnHomepageAndWebsite() {
        assertSwipeUpOnAddressBarOpensTabTray()

        tabTrayScreen.tapOnNewTabButton()
        browserScreen.dismissMicrosurveyIfExists()
        browserScreen.openURL(path(forTestPage: TestPages.exampleHTML))
        waitUntilPageLoad()
        waitForTabsButton()

        assertSwipeUpOnAddressBarOpensTabTray()
    }

    private func assertSwipeUpOnAddressBarOpensTabTray() {
        browserScreen.swipeUpOnAddressBar()
        tabTrayScreen.assertNewTabButtonExist()
    }
}
