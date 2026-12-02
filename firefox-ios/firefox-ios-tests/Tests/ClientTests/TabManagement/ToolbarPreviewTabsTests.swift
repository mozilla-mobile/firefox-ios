// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import UIKit

@testable import Client

final class ToolbarPreviewTabsTests: TabManagerTestsBase {
    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in
            TabGroupsFeature(variables)
        }
        try await super.tearDown()
    }

    @MainActor
    func testPreviews_atEitherEnd_useTheTwoClosestTabs() throws {
        let tabs = generateTabsWithScreenshots(count: 4)
        let manager = createSubject(tabs: tabs)

        manager.selectTab(tabs[3])
        let last = try XCTUnwrap(ToolbarPreviewTabs(tabManager: manager))
        XCTAssertTrue(last.previous === tabs[2])
        XCTAssertTrue(last.next === tabs[1])

        manager.selectTab(tabs[0])
        let first = try XCTUnwrap(ToolbarPreviewTabs(tabManager: manager))
        XCTAssertTrue(first.previous === tabs[2])
        XCTAssertTrue(first.next === tabs[1])

        manager.selectTab(tabs[1])
        let middle = try XCTUnwrap(ToolbarPreviewTabs(tabManager: manager))
        XCTAssertTrue(middle.previous === tabs[0])
        XCTAssertTrue(middle.next === tabs[2])
    }

    @MainActor
    func testPreviews_withTooFewTabs_leaveMissingSlotsEmpty() throws {
        let tabs = generateTabsWithScreenshots(count: 2)
        let manager = createSubject(tabs: tabs)

        manager.selectTab(tabs[1])
        let previews = try XCTUnwrap(ToolbarPreviewTabs(tabManager: manager))

        XCTAssertTrue(previews.previous === tabs[0])
        XCTAssertNil(previews.next)
    }

    @MainActor
    func testPreviews_withSingleTab_areEmpty() throws {
        let tabs = generateTabsWithScreenshots(count: 1)
        let manager = createSubject(tabs: tabs)

        manager.selectTab(tabs[0])
        let previews = try XCTUnwrap(ToolbarPreviewTabs(tabManager: manager))

        XCTAssertNil(previews.previous)
        XCTAssertNil(previews.next)
    }

    @MainActor
    func testPreviews_skipTabsWithoutScreenshotUnlessNotRequired() throws {
        let tabs = generateTabs(count: 3)
        tabs[0].setScreenshot(UIImage())
        let manager = createSubject(tabs: tabs)
        manager.selectTab(tabs[2])

        let withScreenshots = try XCTUnwrap(ToolbarPreviewTabs(tabManager: manager))
        let withoutScreenshots = try XCTUnwrap(ToolbarPreviewTabs(tabManager: manager, requiresScreenshot: false))

        XCTAssertTrue(withScreenshots.previous === tabs[0])
        XCTAssertNil(withScreenshots.next)
        XCTAssertTrue(withoutScreenshots.previous === tabs[1])
        XCTAssertTrue(withoutScreenshots.next === tabs[0])
    }

    @MainActor
    func testPreviews_withFlagDisabled_useOnlyImmediateNeighbours() throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let tabs = generateTabs(count: 3)
        let manager = createSubject(tabs: tabs)
        manager.selectTab(tabs[2])

        let previews = try XCTUnwrap(ToolbarPreviewTabs(tabManager: manager))

        XCTAssertTrue(previews.previous === tabs[1])
        XCTAssertNil(previews.next)
    }

    @MainActor
    func testPreviews_atEndOfGroup_ignoreTabsOutsideTheGroup() throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 4)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        manager.createTabGroup(name: "Work", tabIDs: [tabs[0].tabUUID, tabs[2].tabUUID])
        tabs[0].setScreenshot(UIImage())
        tabs[1].setScreenshot(UIImage())
        manager.selectTab(tabs[2])

        let previews = try XCTUnwrap(ToolbarPreviewTabs(tabManager: manager))

        XCTAssertTrue(previews.previous === tabs[0])
        XCTAssertNil(previews.next)
    }

    @MainActor
    private func generateTabsWithScreenshots(count: Int) -> [Tab] {
        let tabs = generateTabs(count: count)
        for tab in tabs {
            tab.setScreenshot(UIImage())
        }
        return tabs
    }
}
