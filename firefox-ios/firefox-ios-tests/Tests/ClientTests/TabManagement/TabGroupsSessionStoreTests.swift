// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import Client

final class TabGroupsSessionStoreTests: TabManagerTestsBase {
    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @MainActor
    func testWindowsKeepIndependentGroupsAndSelection() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let firstManager = createSubject(groupManager: groups)
        let secondManager = createSubject(windowUUID: UUID(), groupManager: groups)
        defer {
            TabGroupsSessionStore.removeController(for: firstManager.windowUUID)
            TabGroupsSessionStore.removeController(for: secondManager.windowUUID)
        }
        let first = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: firstManager.windowUUID, tabManager: firstManager))
        let second = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: secondManager.windowUUID, tabManager: secondManager))
        let id = try XCTUnwrap(first.createGroup(name: "Work", normalTabIDs: []))
        XCTAssertTrue(first === TabGroupsSessionStore.controller(for: firstManager.windowUUID))
        XCTAssertEqual(first.state.groups.map(\.id), [id])
        XCTAssertTrue(second.state.groups.isEmpty)
        XCTAssertEqual(first.state.selectedGroupID, id)
        XCTAssertNil(second.state.selectedGroupID)
    }

    @MainActor
    func testRemovingWindowOnlyDiscardsSelection() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }
        let previous = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        let tab = manager.addTab(zombie: true)
        let id = try XCTUnwrap(previous.createGroup(name: "Work", tabIDs: [tab.tabUUID], normalTabIDs: [tab.tabUUID]))
        TabGroupsSessionStore.removeController(for: manager.windowUUID)
        let replacement = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        XCTAssertFalse(previous === replacement)
        XCTAssertEqual(replacement.state.groups.map(\.id), [id])
        XCTAssertNil(replacement.state.selectedGroupID)
    }

    @MainActor
    func testTabsForSelectedTab_withFreshController_usesSelectedTabsGroup() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 4)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        groups.assign([tabs[0], tabs[2]], to: groupID)
        manager.selectTab(tabs[2])
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }
        let controller = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        XCTAssertEqual(controller.state.selectedGroupID, groupID)

        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), [tabs[0], tabs[2]])
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: manager.normalTabs.map(\.tabUUID)),
                       [tabs[0].tabUUID, tabs[2].tabUUID])

        manager.selectTab(tabs[1])

        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), [tabs[1], tabs[3]])
        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: manager.normalTabs.map(\.tabUUID)),
                       [tabs[1].tabUUID, tabs[3].tabUUID])
    }

    @MainActor
    func testTabsForSelectedTab_withMissingGroup_matchesAllTabs() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 3)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        groups.assign([tabs[2]], to: groupID)
        tabs[1].groupID = UUID()
        manager.selectTab(tabs[1])
        let controller = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }

        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), [tabs[0], tabs[1]])
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: manager.normalTabs.map(\.tabUUID)),
                       [tabs[0].tabUUID, tabs[1].tabUUID])
        XCTAssertEqual(controller.ungroupedTabCount, 2)
        XCTAssertNil(TabGroupsSessionStore.groupIDForNewBrowserTab(in: manager))
        XCTAssertNil(TabGroupsSessionStore.groupIDForNewBrowserTab(in: manager, parentTab: tabs[1]))
        XCTAssertEqual(TabGroupsSessionStore.groupIDForNewBrowserTab(in: manager, parentTab: tabs[2]), groupID)
    }

    @MainActor
    func testTabsForSelectedTab_withPrivateSelection_keepsPrivateTabsSeparate() {
        let normalTabs = generateTabs(count: 2)
        let privateTabs = generateTabs(ofType: .privateAny, count: 2)
        let manager = createSubject(tabs: normalTabs + privateTabs)
        manager.selectTab(privateTabs[0])

        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), privateTabs)
    }

    @MainActor
    func testTabsForSelectedTab_withoutSelection_returnsNoNeighbors() {
        let manager = createSubject(tabs: generateTabs(count: 2))

        XCTAssertTrue(TabGroupsSessionStore.tabsForSelectedTab(in: manager).isEmpty)
    }

    @MainActor
    func testTabsForSelectedTab_withFlagDisabled_doesNotFilterNormalTabs() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        groups.assign([tabs[0]], to: groupID)
        manager.selectTab(tabs[0])

        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), tabs)
        XCTAssertNil(TabGroupsSessionStore.groupIDForNewBrowserTab(in: manager))
    }

    @MainActor
    func testController_withFlagDisabled_doesNotCreateAControllerOrFilterNormalTabs() {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let groups = MockTabGroupManager()
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }

        XCTAssertNil(TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        manager.selectTab(tabs[0])
        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), tabs)
        XCTAssertTrue(groups.loadedGroups.isEmpty)
    }

    @MainActor
    func testController_withoutGroupManager_keepsNormalTabsVisible() {
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs)
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }

        XCTAssertNil(TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        manager.selectTab(tabs[0])
        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), tabs)
    }

    @MainActor
    func testNewBrowserTab_usesActualSelectionInsteadOfAnExplicitTrayDestination() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let currentGroup = try groups.createGroup(title: "Current")
        let trayGroup = try groups.createGroup(title: "Tray")
        let currentTab = manager.addTab(zombie: true, groupID: currentGroup)
        manager.selectTab(currentTab)
        let controller = try XCTUnwrap(TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }
        controller.selectGroup(id: trayGroup)
        XCTAssertTrue(TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager) === controller)

        let tab = manager.addTab(zombie: true, groupID: TabGroupsSessionStore.groupIDForNewBrowserTab(in: manager))

        XCTAssertEqual(tab.groupID, currentGroup)
        XCTAssertEqual(manager.memberIDs(of: currentGroup), [currentTab.tabUUID, tab.tabUUID])
        XCTAssertEqual(controller.state.selectedGroupID, trayGroup)
    }

    @MainActor
    func testNewBrowserTab_fromPrivateBrowsing_preservesTheLastNormalGroup() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let group = try groups.createGroup(title: "Work")
        let normal = manager.addTab(zombie: true, groupID: group)
        manager.selectTab(normal)
        let controller = try XCTUnwrap(TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }
        let privateTab = manager.addTab(zombie: true, isPrivate: true)
        manager.selectTab(privateTab)

        let tab = manager.addTab(zombie: true, groupID: TabGroupsSessionStore.groupIDForNewBrowserTab(in: manager))

        XCTAssertEqual(tab.groupID, group)
        XCTAssertEqual(controller.state.selectedGroupID, group)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testController_whenReattached_ignoresThePreviousManagersSelection() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let first = createSubject(groupManager: groups)
        let firstGroup = try groups.createGroup(title: "First")
        let secondGroup = try groups.createGroup(title: "Second")
        let firstTab = first.addTab(zombie: true, groupID: firstGroup)
        first.selectTab(firstTab)
        let controller = try XCTUnwrap(TabGroupsSessionStore.controller(for: first.windowUUID, tabManager: first))
        defer { TabGroupsSessionStore.removeController(for: first.windowUUID) }
        let second = createSubject(windowUUID: first.windowUUID, groupManager: groups)
        let secondTab = second.addTab(zombie: true, groupID: secondGroup)
        second.selectTab(secondTab)

        let reattached = TabGroupsSessionStore.controller(for: first.windowUUID, tabManager: second)
        first.selectTab(firstTab)

        XCTAssertTrue(reattached === controller)
        XCTAssertEqual(controller.state.selectedGroupID, secondGroup)
    }
}
