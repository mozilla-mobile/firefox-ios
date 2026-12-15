// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

class PrintTests: BaseTestCase {
    private var browserScreen: BrowserScreen!
    private var toolbarScreen: ToolbarScreen!
    private var mainMenuScreen: MainMenuScreen!
    private var tabTrayScreen: TabTrayScreen!
    private var printScreen: PrintScreen!

    override func setUp() async throws {
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        mainMenuScreen = MainMenuScreen(app: app)
        tabTrayScreen = TabTrayScreen(app: app)
        printScreen = PrintScreen(app: app)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3167647
    // Regression
    func testValidatePrintOption() {
        openUrlAndValidatePrintOptions()
        toolbarScreen.openTabTray()
        tabTrayScreen.switchToPrivateMode()
        tabTrayScreen.tapOnNewTabButton()
        openUrlAndValidatePrintOptions()
    }

    private func openUrlAndValidatePrintOptions() {
        browserScreen.openURL(path(forTestPage: TestPages.mozillaBook))
        waitUntilPageLoad()
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.expandMenuIfNeeded()
        mainMenuScreen.tapPrint()
        printScreen.assertPrintOptionsDisplayed()
        printScreen.closePrintOptions()
        waitForTabsButton()
    }
}
