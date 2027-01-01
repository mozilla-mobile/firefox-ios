// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common

class StoryTests: FeatureFlaggedTestBase {
    private var browserScreen: BrowserScreen!
    private var newsScreen: NewsScreen!
    private var settingScreen: SettingScreen!
    private var settingsHomepageScreen: SettingsHomepageScreen!
    private var toolbarScreen: ToolbarScreen!

    override func setUp() async throws {
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
        newsScreen = NewsScreen(app: app)
        settingScreen = SettingScreen(app: app)
        settingsHomepageScreen = SettingsHomepageScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
    }

    private func setStories(isOn: Bool) {
        toolbarScreen.openSettingsFromMenu()
        settingScreen.openHomepageSettings()
        settingsHomepageScreen.setStoriesSwitch(isOn: isOn)
        settingScreen.tapBackToSettings()
        settingScreen.closeSettingsWithDoneButton()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2306924
    func testNewsStoriesEnabledByDefault() throws {
        app.launch()

        newsScreen.scrollToNewsSection()
        newsScreen.assertNewsSectionExists()
        newsScreen.assertStoryCount(minimum: 2)

        // Disable Stories
        setStories(isOn: false)
        newsScreen.scrollToNewsSection()
        newsScreen.assertNewsSectionDoesNotExist()

        // Enable it again
        setStories(isOn: true)
        newsScreen.scrollToNewsSection()
        newsScreen.assertNewsSectionExists()

        // Tap on the first News element
        newsScreen.tapFirstStoryCell()
        waitUntilPageLoad()
        // A loaded host always contains a dot, the address bar placeholder does not
        browserScreen.assertAddressBarContains(value: ".")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2855360
    func testValidateNewsContextMenu() throws {
        app.launch()

        newsScreen.scrollToNewsSection()
        newsScreen.assertNewsSectionExists()
        // Long tap on one of the stories
        newsScreen.longPressFirstStoryCell()
        // Validate Context menu
        newsScreen.assertStoryContextMenuExists()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4569812
    func testNewsStoryCategoriesFilterStories() throws {
        if !isFennec {
            throw XCTSkip("Skipping testNewsStoryCategoriesFilterStories on Firefox or FirefoxBeta schemas")
        }
        addLaunchArgument(jsonFileName: "homepageStoryCategoriesOn", featureName: "homepage-redesign-feature")
        app.launch()

        newsScreen.scrollToNewsSection()
        newsScreen.assertNewsSectionExists()
        newsScreen.assertAllCategoryButtonExists()
        newsScreen.assertCategoryCount(minimum: 2)

        newsScreen.tapCategoryButton(at: 0)
        newsScreen.assertFirstStoryCellExists()
        newsScreen.tapCategoryButton(at: 1)
        newsScreen.assertFirstStoryCellExists()
        newsScreen.tapAllCategoryButton()
        newsScreen.assertFirstStoryCellExists()
    }
}
