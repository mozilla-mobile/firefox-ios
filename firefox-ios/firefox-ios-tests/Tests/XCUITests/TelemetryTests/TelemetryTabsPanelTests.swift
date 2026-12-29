// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

class TelemetryTabsPanelTests: TelemetryTestCase {
    private var toolBarScreen: ToolbarScreen!
    private var tabTrayScreen: TabTrayScreen!

    override func setUp() async throws {
        try await super.setUp()
        toolBarScreen = ToolbarScreen(app: app)
        tabTrayScreen = TabTrayScreen(app: app)
    }

    override func setUpLaunchArguments() {
        if name.contains("testCreatingGroupFromTrayRecordsMenuTapAndCreationSource") {
            launchArguments += ["\(LaunchArguments.LoadExperiment)defaultEnabledOn",
                                "\(LaunchArguments.ExperimentFeatureName)tab-groups-feature"]
        }
        super.setUpLaunchArguments()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4567972
    // Telemetry
    func testTabSelectedRecordsSelectedTabIndex() {
        toolBarScreen.assertTabsButtonExists()
        openNewTabFromTabTray() // Tab 2
        openNewTabFromTabTray() // Tab 3
        toolBarScreen.tapOnTabsButton()
        tabTrayScreen.assertTabCount(3)

        // The middle tab of three, so reporting the first or the last tab fails the assertion
        tabTrayScreen.tapTabAtIndex(index: 1)
        toolBarScreen.assertTabsButtonExists()

        telemetry.assertEventRecorded(
            category: "tabs_panel",
            name: "tab_selected",
            extras: ["mode": "normal", "selected_tab_index": "1"]
        )
        telemetry.assertEventRecorded(
            category: "tabs_panel",
            name: "new_tab_button_tapped",
            extras: ["mode": "normal"],
            count: 2
        )
    }

    func testCreatingGroupFromTrayRecordsMenuTapAndCreationSource() throws {
        try XCTSkipIf(isFirefox || isFirefoxBeta, "Requires a local Tab Groups experiment override.")
        toolBarScreen.assertTabsButtonExists()
        toolBarScreen.tapOnTabsButton()
        tabTrayScreen.createTabGroup(named: "Work")

        telemetry.assertEventRecorded(
            category: "tab_groups",
            name: "created",
            extras: ["source": "tab_groups_menu"]
        )
        telemetry.assertEventRecorded(category: "tab_groups", name: "tab_groups_menu_tapped", submission: .appSubmitted)
        telemetry.assertEventRecorded(category: "tab_groups", name: "creation_flow_started", submission: .appSubmitted)
    }

    private func openNewTabFromTabTray() {
        toolBarScreen.tapOnTabsButton()
        tabTrayScreen.tapOnNewTabButton()
        toolBarScreen.assertTabsButtonExists()
    }
}
