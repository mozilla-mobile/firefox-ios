// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

final class ZoomingTests: BaseTestCase {
    private var zoomBar: ZoomBarScreen!
    private var browserScreen: BrowserScreen!
    private var toolbarScreen: ToolbarScreen!
    private var mainMenuScreen: MainMenuScreen!
    private var tabTrayScreen: TabTrayScreen!

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        setUpApp() // prepares launch arguments
        zoomBar = ZoomBarScreen(app: app)
        browserScreen = BrowserScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        mainMenuScreen = MainMenuScreen(app: app)
        tabTrayScreen = TabTrayScreen(app: app)
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = UIDeviceOrientation.portrait
        try await super.tearDown()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306947
    // Smoketest
    func testZoomingActions() {
        // Navigate to Zoom panel
        openURLAndNavigateToZoom(index: 0)
        XCTAssertEqual(zoomBar.currentZoomPercent(), "100%")

        // Zoom In: 100 -> 110 -> 125 -> 150
        zoomInAndAssert(levels: ["110%", "125%"])

        zoomBar.assertBookTextHeightChanged {
            zoomBar.tapZoomIn()
        }

        zoomBar.assertZoomPercent("150%")

        // Zoom Out back to 100%
        zoomOutAndAssert(levels: ["125%", "110%"])

        zoomBar.assertBookTextHeightChanged {
            zoomBar.tapZoomOut()
        }
        zoomBar.assertZoomPercent("100%")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3003915
    // Regression
    func testZoomingActionsLandscape() {
        openURLAndNavigateToZoom(index: 0)

        XCUIDevice.shared.orientation = .landscapeLeft
        waitForRotation(to: .landscapeLeft)
        validateZoomActionsLandscape()

        // Change to portrait and enter in the Tab Tray
        XCUIDevice.shared.orientation = .portrait
        waitForRotation(to: .portrait)
        toolbarScreen.openTabTray()

        // Switch to the private mode and check again the zoom
        tabTrayScreen.switchToPrivateMode()
        openURLAndNavigateToZoom(index: 0, startingInTabTray: true)
        validateZoomActions()

        // Repeat the sequence again
        XCUIDevice.shared.orientation = .landscapeLeft
        waitForRotation(to: .landscapeLeft)
        validateZoomActionsLandscape()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306949
    func testZoomForceCloseFirefox() {
        openURLAndNavigateToZoom(index: 0)

        XCTAssertEqual(zoomBar.currentZoomPercent(), "100%")

        // Zoom to 150%; check visual changes in the first and last zoom
        zoomBar.assertBookTextHeightChanged { zoomBar.tapZoomIn() }
        zoomBar.assertZoomPercent("110%")
        zoomBar.tapZoomIn()
        zoomBar.assertZoomPercent("125%")
        zoomBar.assertBookTextHeightChanged { zoomBar.tapZoomIn() }
        zoomBar.assertZoomPercent("150%")

        // Close the app from the app switcher and rerun the app
        closeFromAppSwitcherAndRelaunch()

        openURLAndNavigateToZoom(index: 0)

        // 150% should persist
        zoomBar.assertZoomPercent("150%")

        // Zoom Out to 100%
        zoomOutAndAssert(levels: ["125%", "110%"])
        zoomBar.assertBookTextHeightChanged { zoomBar.tapZoomOut() } // 100%
        zoomBar.assertZoomPercent("100%")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306948
    // Regression
    func testSwitchingZoomedTabs() {
        validateZoomLevelOnSwitchingTabs(inPrivateMode: false)
        // Repeat all steps in private browsing
        toolbarScreen.openTabTray()
        tabTrayScreen.switchToPrivateMode()
        validateZoomLevelOnSwitchingTabs(inPrivateMode: true)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306948
    // Regression
    func testSwitchingZoomedTabsLandscape() {
        XCUIDevice.shared.orientation = UIDeviceOrientation.landscapeLeft
        waitForRotation(to: .landscapeLeft)
        waitForTabsButtonHittable()
        validateZoomLevelOnSwitchingTabs(inPrivateMode: false)
    }

    // Helpers
    /// Opens `websites[index]` in a new tab, then the Page Zoom bar.
    /// - Parameter startingInTabTray: the tab tray is already open, so only its New Tab button is tapped.
    private func openURLAndNavigateToZoom(index: Int, startingInTabTray: Bool = false) {
        let websites: [String] = ["http://localhost:\(serverPort)/test-fixture/\(TestPages.findInPage)",
                                  "www.mozilla.org",
                                  "www.google.com"
        ]
        if startingInTabTray {
            tabTrayScreen.tapOnNewTabButton()
        } else {
            toolbarScreen.openNewTabFromTabTray()
        }
        browserScreen.openURL(websites[index])
        waitUntilPageLoad()
        openPageZoom()
    }

    private func openPageZoom() {
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.expandMenuIfNeeded()
        mainMenuScreen.tapPageZoom()
    }

    private func validateZoomActions() {
        zoomBar.assertBookTextHeightChanged { zoomBar.tapZoomIn() }
        zoomBar.assertZoomPercent("110%")

        zoomBar.tapZoomIn()
        zoomBar.assertZoomPercent("125%")

        zoomBar.assertBookTextHeightChanged { zoomBar.tapZoomIn() }
        zoomBar.assertZoomPercent("150%")

        zoomBar.tapZoomOut()
        zoomBar.assertZoomPercent("125%")

        zoomBar.tapZoomOut()
        zoomBar.assertZoomPercent("110%")

        zoomBar.assertBookTextHeightChanged { zoomBar.tapZoomOut() }
        zoomBar.assertZoomPercent("100%")
    }

    private func validateZoomActionsLandscape() {
        zoomBar.assertBookTextHeightChanged { zoomBar.tapZoomOut() }
        zoomBar.assertZoomPercent("90%")

        zoomBar.tapZoomOut()
        zoomBar.assertZoomPercent("75%")

        zoomBar.assertBookTextHeightChanged { zoomBar.tapZoomOut() }
        zoomBar.assertZoomPercent("50%")

        browserScreen.scrollPageDown()
        browserScreen.scrollPageUp()
        zoomBar.tapZoomIn()
        zoomBar.assertZoomPercent("75%")

        zoomBar.tapZoomIn()
        zoomBar.assertZoomPercent("90%")

        zoomBar.assertBookTextHeightChanged { zoomBar.tapZoomIn() }  // 100
        zoomBar.assertZoomPercent("100%")
    }

    /// - Parameter inPrivateMode: the private tray starts empty and open, while the regular one
    /// already holds the launch tab at index 0.
    private func validateZoomLevelOnSwitchingTabs(inPrivateMode: Bool) {
        let firstTabIndex = inPrivateMode ? 0 : 1
        openURLAndNavigateToZoom(index: 0, startingInTabTray: inPrivateMode)
        zoomBar.tapZoomIn(times: 4)
        zoomBar.assertZoomPercent("175%")

        openURLAndNavigateToZoom(index: 1)
        zoomBar.tapZoomIn(times: 1)
        zoomBar.assertZoomPercent("110%")

        // Open a new tab from the TabTray → website[2] → keep 100%
        openURLAndNavigateToZoom(index: 2)
        zoomBar.assertZoomPercent("100%")

        // Reopen the tab 0 (should be in 175%), then zoom out to 100%
        selectTabTrayWebsites(tab: firstTabIndex)
        zoomBar.assertZoomPercent("175%")
        zoomBar.tapZoomOut(times: 4)

        // Open the tab 1 (should be in 110%), zoom out to 100%
        selectTabTrayWebsites(tab: firstTabIndex + 1)
        zoomBar.assertZoomPercent("110%")
        zoomBar.tapZoomOut(times: 1)

        // Open the tab 2 (should be in 100%)
        selectTabTrayWebsites(tab: firstTabIndex + 2)
        zoomBar.assertZoomPercent("100%")
    }

    private func selectTabTrayWebsites(tab: Int) {
        toolbarScreen.openTabTray()
        tabTrayScreen.tapTabAtIndex(index: tab)
        waitUntilPageLoad()
        // Tap on the hamburger menu -> Tap on Zoom
        openPageZoom()
    }

    private func zoomInAndAssert(levels: [String]) {
        for level in levels {
            zoomBar.tapZoomIn()
            zoomBar.assertZoomPercent(level)
        }
    }

    private func zoomOutAndAssert(levels: [String]) {
        for level in levels {
            zoomBar.tapZoomOut()
            zoomBar.assertZoomPercent(level)
        }
    }
}
