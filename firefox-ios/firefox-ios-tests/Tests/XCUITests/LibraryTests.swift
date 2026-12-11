// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

class LibraryTests: BaseTestCase {
    private var toolbarScreen: ToolbarScreen!
    private var mainMenuScreen: MainMenuScreen!
    private var libraryScreen: LibraryScreen!

    override func setUp() async throws {
        try await super.setUp()
        toolbarScreen = ToolbarScreen(app: app)
        mainMenuScreen = MainMenuScreen(app: app)
        libraryScreen = LibraryScreen(app: app)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306889
    func testLibraryShortcut() {
        waitForTabsButton()
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.tapBookmarks()
        // The Bookmark panel is displayed
        libraryScreen.assertPanelDisplayed(.bookmarks)
        // Go to a different panel
        // The History Panel is displayed
        libraryScreen.selectPanel(.history)
        libraryScreen.assertPanelDisplayed(.history)
        // The Downloads panel is displayed
        libraryScreen.selectPanel(.downloads)
        libraryScreen.assertPanelDisplayed(.downloads)
        // The Reading List panel is displayed
        libraryScreen.selectPanel(.readingList)
        libraryScreen.assertPanelDisplayed(.readingList)
    }
}
