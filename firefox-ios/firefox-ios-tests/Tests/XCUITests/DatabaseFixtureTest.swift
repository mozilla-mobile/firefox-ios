// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

class DatabaseFixtureTest: BaseTestCase {
    private var toolbarScreen: ToolbarScreen!
    private var mainMenuScreen: MainMenuScreen!
    private var libraryScreen: LibraryScreen!
    private var historyScreen: HistoryScreen!

    let fixtures = [
        "testBookmarksDatabaseFixture": "testBookmarksDatabase1000-places.db",
        "testHistoryDatabaseFixture": "testHistoryDatabase100-places.db"
    ]

    override func setUp() async throws {
        // Test name looks like: "[Class testFunc]", parse out the function name
        let parts = name.replacingOccurrences(of: "]", with: "").split(separator: " ")
        let key = String(parts[1])
        launchArguments = [LaunchArguments.SkipIntro,
                           LaunchArguments.SkipWhatsNew,
                           LaunchArguments.SkipETPCoverSheet,
                           LaunchArguments.LoadDatabasePrefix + fixtures[key]!,
                           LaunchArguments.SkipContextualHints,
                           LaunchArguments.DisableAnimations]
        try await super.setUp()
        toolbarScreen = ToolbarScreen(app: app)
        mainMenuScreen = MainMenuScreen(app: app)
        libraryScreen = LibraryScreen(app: app)
        historyScreen = HistoryScreen(app: app)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2458579
    func testBookmarksDatabaseFixture() {
        toolbarScreen.assertTabsButtonExists()
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.tapBookmarks()
        libraryScreen.assertBookmarkListSnapshotCellCount(1000)
        // Handle termination ourselves as it sometimes hangs when given to xctrunner
        app.terminate()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2459133
    // Regression
    func testHistoryDatabaseFixture() throws {
        toolbarScreen.assertTabsButtonExists()
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.tapHistory()
        if #available(iOS 18, *) {
            historyScreen.assertHistoryListSnapshotChildCount(105)
        } else {
            // For iOS 18, the scrollbars (vertical and horizontal) are included in the table
            historyScreen.assertHistoryListSnapshotChildCount(103)
        }
        app.terminate()
    }
}
