// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import TabDataStore
import XCTest
@testable import Client

final class TabManagerTabGroupsTests: TabManagerTestsBase {
    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @MainActor
    private func createGroupedSubject(tabCount: Int = 3) -> TabManagerImplementation {
        let groups = TabGroupManager()
        groups.load([])
        return createSubject(tabs: generateTabs(count: tabCount), groupManager: groups)
    }

    // MARK: - Membership

    @MainActor
    func testMembershipUsesDurableManagerAndLiveTabGroupID() throws {
        let manager = createGroupedSubject()
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        let first = try XCTUnwrap(manager.createTabGroup(name: "First", tabIDs: [ids[0]]))
        let second = try XCTUnwrap(manager.createTabGroup(name: "Second"))

        manager.moveTabs([ids[0], ids[0]], toGroup: second)
        manager.selectTabGroup(second, selectingTab: false)

        XCTAssertEqual(manager.memberIDs(of: first), [])
        XCTAssertEqual(tabs[0].groupID, second)
        XCTAssertEqual(manager.visibleTabIDs, [ids[0]])
        manager.moveTabs([ids[0]], toGroup: nil)
        manager.selectTabGroup(nil, selectingTab: false)
        XCTAssertNil(tabs[0].groupID)
        XCTAssertEqual(manager.visibleTabIDs, ids)
    }

    @MainActor
    func testCreatingGroupWithTabs_savesTheGroupAndTheTabRecords() async throws {
        let manager = createGroupedSubject()
        manager.tabRestoreHasFinished = true
        let ids = manager.normalTabs.map(\.tabUUID)
        let saved = expectation(description: "Membership is saved")
        saved.assertForOverFulfill = false
        mockTabStore.onSave = { window in
            if window.tabData.first?.groupID != nil { saved.fulfill() }
        }

        let id = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [ids[0]]))
        await fulfillment(of: [saved], timeout: 5)

        XCTAssertEqual(mockTabStore.saveWindowData?.tabData.map(\.groupID), [id, nil, nil])
        XCTAssertEqual(mockTabStore.saveWindowData?.tabGroupData.map(\.id), [id])
    }

    @MainActor
    func testMovingTabs_withoutMultiWindow_leavesOtherWindowsGroupsAlone() throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: false) }
        let manager = createGroupedSubject()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let ids = manager.normalTabs.map(\.tabUUID)
        let other = openOtherWindow(tabs: [])
        let otherGroups = try XCTUnwrap(other.tabGroupManager)
        let group = try groups.createGroup(title: "Work")

        manager.moveTabs([ids[0]], toGroup: group)

        XCTAssertEqual(manager.tabGroups.map(\.id), [group])
        XCTAssertTrue(other.tabGroups.isEmpty)
        XCTAssertNil(other.selectedTabGroupID)
        XCTAssertFalse(otherGroups.containsGroup(group))
    }

    @MainActor
    func testMultiWindow_listsOtherWindowsGroupsButOnlyTheirWindowCanShowThem() throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: true) }
        let manager = createGroupedSubject()
        registerWindow(manager)
        let other = openOtherWindow(tabs: [])
        let group = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [manager.normalTabs[0].tabUUID]))

        other.selectTabGroup(group, selectingTab: false)

        XCTAssertEqual(other.tabGroups.map(\.id), [group])
        XCTAssertEqual(other.tabGroupsHeldByOtherWindows.map(\.windowUUID), [manager.windowUUID])
        XCTAssertEqual(other.otherWindowHolding(group), manager.windowUUID)
        XCTAssertFalse(other.canMoveTabs(toGroup: group))
        XCTAssertNil(other.selectedTabGroupID)
        XCTAssertEqual(manager.tabGroups.map(\.id), [group])
        XCTAssertNil(manager.otherWindowHolding(group))
        XCTAssertTrue(manager.canMoveTabs(toGroup: group))
    }

    @MainActor
    func testWindowsKeepIndependentGroupsAndSelection() throws {
        let groups = TabGroupManager()
        groups.load([])
        let firstManager = createSubject(groupManager: groups)
        let secondManager = createSubject(windowUUID: UUID(), groupManager: groups)

        let id = try XCTUnwrap(firstManager.createTabGroup(name: "Work"))

        XCTAssertEqual(firstManager.tabGroups.map(\.id), [id])
        XCTAssertTrue(secondManager.tabGroups.isEmpty)
        XCTAssertEqual(firstManager.selectedTabGroupID, id)
        XCTAssertNil(secondManager.selectedTabGroupID)
    }

    @MainActor
    func testSwitchingDestinationsPreservesGroupMembershipAndTabs() throws {
        let manager = createGroupedSubject()
        let ids = manager.normalTabs.map(\.tabUUID)
        let id = try XCTUnwrap(manager.createTabGroup(name: "Saved", tabIDs: [ids[0]]))

        manager.selectTabGroup(nil, selectingTab: false)

        XCTAssertEqual(manager.memberIDs(of: id), [ids[0]])
        XCTAssertNil(manager.selectedTabGroupID)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), ids)
        manager.selectTabGroup(id, selectingTab: false)
        XCTAssertEqual(manager.visibleTabIDs, [ids[0]])
    }

    @MainActor
    func testUngroupPreservesTabsAndDeleteRemovesThem() throws {
        let manager = createGroupedSubject()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        let id = try XCTUnwrap(manager.createTabGroup(name: "First", tabIDs: [ids[0]]))

        try manager.ungroupTabGroup(id)

        XCTAssertEqual(manager.normalTabs.count, 3)
        XCTAssertNil(tabs[0].groupID)
        XCTAssertNil(manager.selectedTabGroupID)
        let deleted = try XCTUnwrap(manager.createTabGroup(name: "Second", tabIDs: [ids[0]]))
        try manager.deleteTabGroup(deleted)
        XCTAssertFalse(manager.normalTabs.contains { $0.tabUUID == ids[0] })
        XCTAssertTrue(groups.groups.isEmpty)
        XCTAssertNil(manager.selectedTabGroupID)
    }

    @MainActor
    func testUpdateGroup_persistsIconColorAndOrder() throws {
        let manager = createGroupedSubject()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        _ = try XCTUnwrap(manager.createTabGroup(name: "First"))
        let second = try XCTUnwrap(manager.createTabGroup(name: "Second"))
        let color = CodableColor(red: 0.20, green: 0.62, blue: 0.32)

        manager.updateTabGroup(second, name: " Work ", icon: .sfSymbol("bag.fill"), color: color)

        let restored = TabGroupManager()
        restored.load(groups.groups.map(\.data))
        XCTAssertEqual(restored.groups.map(\.title), ["First", "Work"])
        XCTAssertEqual(restored.groups.last?.icon, .sfSymbol("bag.fill"))
        XCTAssertEqual(restored.groups.last?.color, color)
    }

    @MainActor
    func testInvalidNameAndPrivateMembershipAreRejected() throws {
        let manager = createGroupedSubject()
        XCTAssertNil(manager.createTabGroup(name: "  "))
        let privateTab = manager.addTab(nil, isPrivate: true)

        let id = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [privateTab.tabUUID]))

        XCTAssertTrue(manager.memberIDs(of: id).isEmpty)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testMoveAvailabilityAllowsUngroupedLocalAndEmptyUnownedGroups() throws {
        let manager = createGroupedSubject()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let ids = manager.normalTabs.map(\.tabUUID)
        let local = try XCTUnwrap(manager.createTabGroup(name: "Local", tabIDs: [ids[0]]))
        let empty = try groups.createGroup(title: "Empty")

        XCTAssertTrue(manager.canMoveTabs(toGroup: nil))
        XCTAssertTrue(manager.canMoveTabs(toGroup: local))
        XCTAssertTrue(manager.canMoveTabs(toGroup: empty))
        XCTAssertFalse(manager.canMoveTabs(toGroup: UUID()))
    }

    @MainActor
    func testTabsWhoseGroupIsMissingFromTheCatalog_showInAllTabs() {
        let manager = createGroupedSubject()
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        tabs[0].groupID = UUID()

        XCTAssertNil(manager.tabGroupID(for: ids[0]))
        XCTAssertEqual(manager.visibleTabIDs, ids)
        XCTAssertEqual(manager.ungroupedTabCount, 3)
    }

    // MARK: - Following the selected tab

    @MainActor
    func testSelectingGroupedTab_showsItsGroupAndRemembersTheTab() throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        let tab = manager.addTab(zombie: true, groupID: groupID)

        manager.selectTab(tab)

        XCTAssertEqual(manager.selectedTabGroupID, groupID)
        XCTAssertEqual(manager.preferredTabID, tab.tabUUID)
    }

    @MainActor
    func testLoadingGroups_whilePrivate_showsTheMostRecentNormalTabsGroup() {
        let manager = createSubject(groupManager: TabGroupManager())
        let normal = manager.addTab(zombie: true)
        let older = manager.addTab(zombie: true)
        normal.lastExecutedTime = 20
        older.lastExecutedTime = 10
        let privateTab = manager.addTab(zombie: true, isPrivate: true)
        manager.selectTab(privateTab)
        let group = TabGroup(title: "Last normal group")
        normal.groupID = group.id

        manager.loadTabGroups([group].map(\.data))

        XCTAssertEqual(manager.selectedTabGroupID, group.id)
        XCTAssertTrue(manager.selectedTab === privateTab)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testBrowserSelection_followsNormalGroupsAndPreservesContextDuringPrivateBrowsing() throws {
        mockProfile.prefs.setBool(false, forKey: PrefsKeys.Settings.closePrivateTabs)
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let firstGroup = try groups.createGroup(title: "Work")
        let secondGroup = try groups.createGroup(title: "Home")
        let first = manager.addTab(zombie: true, groupID: firstGroup)
        let second = manager.addTab(zombie: true, groupID: secondGroup)
        let privateTab = manager.addTab(zombie: true, isPrivate: true)

        manager.selectTab(first)
        XCTAssertEqual(manager.selectedTabGroupID, firstGroup)
        manager.selectTab(privateTab)
        XCTAssertEqual(manager.selectedTabGroupID, firstGroup)
        manager.selectTab(second)
        XCTAssertEqual(manager.selectedTabGroupID, secondGroup)
        manager.moveTabs([second.tabUUID], toGroup: firstGroup)
        XCTAssertEqual(manager.selectedTabGroupID, firstGroup)
        manager.moveTabs([second.tabUUID], toGroup: nil)
        XCTAssertNil(manager.selectedTabGroupID)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testExplicitDestination_survivesMetadataChangesUntilItsTabIsSelected() throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let currentGroup = try groups.createGroup(title: "Current")
        let destination = try groups.createGroup(title: "Empty")
        let selected = manager.addTab(zombie: true, groupID: currentGroup)
        manager.selectTab(selected)
        manager.selectTabGroup(destination, selectingTab: false)

        manager.updateTabGroup(currentGroup, name: "Renamed", icon: TabGroup.defaultIcon, color: TabGroup.defaultColor)
        manager.selectTab(selected)

        XCTAssertEqual(manager.selectedTabGroupID, destination)
        XCTAssertTrue(manager.selectedTab === selected)
        manager.selectTabGroup(destination, selectingTab: true)
        XCTAssertEqual(manager.selectedTabGroupID, destination)
        XCTAssertEqual(manager.selectedTab?.groupID, destination)
        XCTAssertEqual(manager.normalTabs.count, 2)
        manager.selectTabGroup(nil, selectingTab: false)
        manager.selectTabGroup(destination, selectingTab: true)
        let selectedDestinationTab = try XCTUnwrap(manager.selectedTab)
        manager.moveTabs([selectedDestinationTab.tabUUID], toGroup: currentGroup)
        XCTAssertEqual(manager.selectedTabGroupID, currentGroup)
    }

    @MainActor
    func testColdRestore_showsTheSelectedGroupedTabsGroup() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let group = TabGroup(title: "Stored")
            let data = getMockTabData(count: 1) + getMockTabData(count: 1, groupID: group.id)
            let manager = createSubject(windowUUID: UUID(), groupManager: TabGroupManager())
            let window = WindowData(id: manager.windowUUID,
                                    activeTabId: data[1].id,
                                    tabData: data,
                                    tabGroupData: [group.data])
            mockTabStore.resetMockTabWindowUUIDs()
            mockTabStore.injectMockTabWindowUUID(window.id)
            mockTabStore.fetchTabWindowData = window
            let restored = expectation(description: "Selected grouped tab restored")
            AppEventQueue.wait(for: .tabRestoration(window.id)) { restored.fulfill() }

            manager.restoreTabs()
            await fulfillment(of: [restored], timeout: 10)

            XCTAssertEqual(manager.selectedTab?.tabUUID, data[1].id.uuidString)
            XCTAssertEqual(manager.selectedTabGroupID, group.id)
            XCTAssertEqual(manager.visibleTabIDs, [data[1].id.uuidString])
            for tab in manager.tabs { await tab.close() }
        }
    }

    @MainActor
    func testGroupsLoad_showsTheSelectedTabsGroup() {
        let group = TabGroup(title: "Recovered")
        let manager = createSubject(groupManager: TabGroupManager())
        let tab = manager.addTab(zombie: true, groupID: group.id)
        manager.selectTab(tab)
        XCTAssertNil(manager.selectedTabGroupID)

        manager.loadTabGroups([group].map(\.data))

        XCTAssertEqual(tab.groupID, group.id)
        XCTAssertEqual(manager.selectedTabGroupID, group.id)
        XCTAssertTrue(manager.selectedTab === tab)
    }

    @MainActor
    func testSelection_withFlagDisabled_doesNotChangeGroupContext() throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let group = try groups.createGroup(title: "Work")
        let tab = manager.addTab(zombie: true, groupID: group)
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        manager.selectTab(tab)

        XCTAssertNil(manager.selectedTabGroupID)
    }

    // MARK: - Tabs alongside the selected tab

    @MainActor
    func testTabsInCurrentGroup_usesSelectedTabsGroup() throws {
        let manager = createGroupedSubject(tabCount: 4)
        let tabs = manager.normalTabs
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [tabs[0].tabUUID, tabs[2].tabUUID]))
        manager.selectTab(tabs[2])
        XCTAssertEqual(manager.selectedTabGroupID, groupID)

        XCTAssertEqual(manager.tabsInCurrentGroup, [tabs[0], tabs[2]])
        XCTAssertEqual(manager.visibleTabIDs, [tabs[0].tabUUID, tabs[2].tabUUID])

        manager.selectTab(tabs[1])

        XCTAssertEqual(manager.tabsInCurrentGroup, [tabs[1], tabs[3]])
        XCTAssertNil(manager.selectedTabGroupID)
        XCTAssertEqual(manager.visibleTabIDs, [tabs[1].tabUUID, tabs[3].tabUUID])
    }

    @MainActor
    func testTabsInCurrentGroup_withMissingGroup_matchesAllTabs() throws {
        let manager = createGroupedSubject()
        let tabs = manager.normalTabs
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [tabs[2].tabUUID]))
        tabs[1].groupID = UUID()
        manager.selectTab(tabs[1])

        XCTAssertEqual(manager.tabsInCurrentGroup, [tabs[0], tabs[1]])
        XCTAssertEqual(manager.visibleTabIDs, [tabs[0].tabUUID, tabs[1].tabUUID])
        XCTAssertEqual(manager.ungroupedTabCount, 2)
        XCTAssertNil(manager.groupIDForNewTab(after: nil))
        XCTAssertNil(manager.groupIDForNewTab(after: tabs[1]))
        XCTAssertEqual(manager.groupIDForNewTab(after: tabs[2]), groupID)
    }

    @MainActor
    func testTabsInCurrentGroup_withPrivateSelection_keepsPrivateTabsSeparate() {
        let normalTabs = generateTabs(count: 2)
        let privateTabs = generateTabs(ofType: .privateAny, count: 2)
        let manager = createSubject(tabs: normalTabs + privateTabs)
        manager.selectTab(privateTabs[0])

        XCTAssertEqual(manager.tabsInCurrentGroup, privateTabs)
    }

    @MainActor
    func testTabsInCurrentGroup_withoutSelection_isEmpty() {
        let manager = createSubject(tabs: generateTabs(count: 2))

        XCTAssertTrue(manager.tabsInCurrentGroup.isEmpty)
    }

    @MainActor
    func testTabsInCurrentGroup_withFlagDisabled_doesNotFilterNormalTabs() {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let groups = MockTabGroupManager()
        let tabs = generateTabs(count: 2)
        tabs[0].groupID = UUID()
        let manager = createSubject(tabs: tabs, groupManager: groups)

        manager.selectTab(tabs[0])

        XCTAssertEqual(manager.tabsInCurrentGroup, tabs)
        XCTAssertNil(manager.groupIDForNewTab(after: nil))
        XCTAssertTrue(groups.loadedGroups.isEmpty)
    }

    @MainActor
    func testTabsInCurrentGroup_withoutGroupManager_keepsNormalTabsVisible() {
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs)

        manager.selectTab(tabs[0])

        XCTAssertEqual(manager.tabsInCurrentGroup, tabs)
    }

    // MARK: - New tabs

    @MainActor
    func testNewTab_usesActualSelectionInsteadOfAnExplicitDestination() throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let currentGroup = try groups.createGroup(title: "Current")
        let trayGroup = try groups.createGroup(title: "Tray")
        let currentTab = manager.addTab(zombie: true, groupID: currentGroup)
        manager.selectTab(currentTab)
        manager.selectTabGroup(trayGroup, selectingTab: false)

        let tab = (manager as TabManager).addTab(nil, zombie: true)

        XCTAssertEqual(tab.groupID, currentGroup)
        XCTAssertEqual(manager.memberIDs(of: currentGroup), [currentTab.tabUUID, tab.tabUUID])
        XCTAssertEqual(manager.selectedTabGroupID, trayGroup)
    }

    @MainActor
    func testAddTabsForURLs_joinTheCurrentGroup() throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let group = try groups.createGroup(title: "Work")
        let current = manager.addTab(zombie: true, groupID: group)
        manager.selectTab(current)
        let urls = [URL(string: "https://example.com/a")!, URL(string: "https://example.com/b")!]

        manager.addTabsForURLs(urls, zombie: true)
        manager.addTabsForURLs(urls, zombie: true, shouldSelectTab: false, isPrivate: true)

        XCTAssertEqual(manager.memberIDs(of: group).count, 3)
        XCTAssertEqual(manager.selectedTabGroupID, group)
        XCTAssertTrue(manager.privateTabs.allSatisfy { $0.groupID == nil })
    }

    @MainActor
    func testNewTab_fromPrivateBrowsing_joinsTheLastNormalGroup() throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let group = try groups.createGroup(title: "Work")
        let normal = manager.addTab(zombie: true, groupID: group)
        manager.selectTab(normal)
        let privateTab = manager.addTab(zombie: true, isPrivate: true)
        manager.selectTab(privateTab)

        let tab = (manager as TabManager).addTab(nil, zombie: true)
        let newPrivateTab = (manager as TabManager).addTab(nil, zombie: true, isPrivate: true)

        XCTAssertEqual(tab.groupID, group)
        XCTAssertNil(newPrivateTab.groupID)
        XCTAssertEqual(manager.selectedTabGroupID, group)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testNewTab_afterParent_joinsTheParentsGroup() throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let parentGroup = try groups.createGroup(title: "Parent")
        let selectedGroup = try groups.createGroup(title: "Selected")
        let parent = manager.addTab(zombie: true, groupID: parentGroup)
        let selected = manager.addTab(zombie: true, groupID: selectedGroup)
        manager.selectTab(selected)

        let tab = (manager as TabManager).addTab(nil, afterTab: parent, zombie: true)
        let ungrouped = (manager as TabManager).addTab(nil, zombie: true, groupID: nil)

        XCTAssertEqual(tab.groupID, parentGroup)
        XCTAssertNil(ungrouped.groupID)
    }
}

extension TabManager {
    var visibleTabIDs: [TabUUID] {
        tabsInSelectedTabGroup.map(\.tabUUID)
    }

    func memberIDs(of groupID: TabGroupID) -> [TabUUID] {
        normalTabs.filter { $0.groupID == groupID }.map(\.tabUUID)
    }
}
