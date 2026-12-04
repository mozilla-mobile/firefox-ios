// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common
import Redux
import Shared
import TabDataStore
import UIKit
import WebKit

@testable import Client

final class TabGroupsTabActionsTests: TabManagerTestsBase {
    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @MainActor
    private func createInMemoryManager(tabs: [Tab]) async throws -> (TabManagerImplementation, TabGroupManager) {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        return (createSubject(tabs: tabs, groupManager: groups), groups)
    }

    @MainActor
    func testClosingSelectedUngroupedTabSelectsRightNeighbor() async throws {
        let tabs = generateTabs(count: 3)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        manager.selectTab(tabs[1])
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)
        XCTAssertNil(tabs[2].webView)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[1]])

        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[0].tabUUID, tabs[2].tabUUID])
        XCTAssertTrue(manager.selectedTab === tabs[2])
        XCTAssertNotNil(tabs[2].webView)
        XCTAssertEqual(observer.selections.count, 1)
        let selection = try XCTUnwrap(observer.selections.first)
        XCTAssertTrue(selection.selected === tabs[2])
        XCTAssertTrue(selection.previous === tabs[1])
    }

    @MainActor
    func testClosingSelectedAdjacentGroupTabLoadsAndNotifiesReplacement() async throws {
        let tabs = generateTabs(count: 4)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let ids = tabs.map(\.tabUUID)
        let groupID = try XCTUnwrap(controller.createGroup(name: "Work", tabIDs: [ids[1], ids[2]], normalTabIDs: ids))
        manager.selectTab(tabs[1])
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)
        XCTAssertNil(tabs[2].webView)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[1]])

        XCTAssertTrue(manager.selectedTab === tabs[2])
        XCTAssertEqual(manager.selectedTab?.groupID, groupID)
        XCTAssertNotNil(tabs[2].webView)
        XCTAssertEqual(observer.selections.count, 1)
        let selection = try XCTUnwrap(observer.selections.first)
        XCTAssertTrue(selection.selected === tabs[2])
        XCTAssertTrue(selection.previous === tabs[1])
        try await groups.savePendingChanges()
    }

    @MainActor
    func testClosingSelectedLastTabReportsRemovedTabAsPreviousSelection() async throws {
        let tabs = generateTabs(count: 2)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        manager.selectTab(tabs[1])
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[1]])

        XCTAssertEqual(observer.selections.count, 1)
        let selection = try XCTUnwrap(observer.selections.first)
        XCTAssertTrue(selection.selected === tabs[0])
        XCTAssertTrue(selection.previous === tabs[1])
    }

    @MainActor
    func testClosingInterleavedGroupTabReportsRemovedTabInsteadOfUngroupedTab() async throws {
        let tabs = generateTabs(count: 4)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let ids = tabs.map(\.tabUUID)
        _ = try XCTUnwrap(controller.createGroup(name: "Work", tabIDs: [ids[0], ids[2]], normalTabIDs: ids))
        manager.selectTab(tabs[2])
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[2]])

        XCTAssertEqual(observer.selections.count, 1)
        let selection = try XCTUnwrap(observer.selections.first)
        XCTAssertTrue(selection.selected === tabs[0])
        XCTAssertTrue(selection.previous === tabs[2])
    }

    @MainActor
    func testClosingGroupTabSelectsRightThenLeftNeighborWithinGroup() async throws {
        let tabs = generateTabs(count: 5)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let ids = tabs.map(\.tabUUID)
        let group = try XCTUnwrap(controller.createGroup(name: "Work",
                                                         tabIDs: [ids[0], ids[2], ids[4]],
                                                         normalTabIDs: ids))
        tabs[2].parent = tabs[1]
        manager.selectTab(tabs[2])
        let actions = TabGroupsTabActions(controller: controller, tabManager: manager)

        actions.closeTabs([tabs[2]])
        XCTAssertEqual(manager.selectedTab?.tabUUID, ids[4])

        actions.closeTabs([tabs[4]])
        XCTAssertEqual(manager.selectedTab?.tabUUID, ids[0])
        XCTAssertEqual(controller.state.selectedGroupID, group)
    }

    @MainActor
    func testClosingSelectedTabPrefersSurvivingVisibleParentWhenMostRecent() async throws {
        let tabs = generateTabs(count: 4)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        tabs[2].parent = tabs[0]
        manager.selectTab(tabs[0])
        manager.selectTab(tabs[2])

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[2]])

        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[0].tabUUID)
    }

    @MainActor
    func testClosingNormalTabPreservesPrivateSelectionWithoutSelectingNormalTab() async throws {
        let normalTabs = generateTabs(count: 2)
        let privateTab = try XCTUnwrap(generateTabs(ofType: .privateAny, count: 1).first)
        let (manager, groups) = try await createInMemoryManager(tabs: normalTabs + [privateTab])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        manager.selectTab(privateTab)
        mockThemeManager.setPrivateThemeCalls.removeAll()
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs(normalTabs)

        XCTAssertEqual(manager.selectedTab?.tabUUID, privateTab.tabUUID)
        XCTAssertEqual(manager.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        XCTAssertTrue(manager.normalTabs.isEmpty)
        XCTAssertEqual(mockThemeManager.setPrivateThemeCalls, [true])
        XCTAssertTrue(try XCTUnwrap(observer.selections.first).previous === privateTab)
    }

    @MainActor
    func testClosingBackgroundTabPreservesSelectedNormalTabAfterIndexChanges() async throws {
        let tabs = generateTabs(count: 3)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        manager.selectTab(tabs[2])

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[0]])

        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[2].tabUUID)
    }

    @MainActor
    func testClosingBackgroundTab_withUnchangedSelection_doesNotReselectOrUpdateLastUsedTime() async throws {
        let tabs = generateTabs(count: 3)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        manager.selectTab(tabs[0])
        tabs[0].lastExecutedTime = testDate.toTimestamp()
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[2]])

        XCTAssertTrue(manager.selectedTab === tabs[0])
        XCTAssertEqual(tabs[0].lastExecutedTime, testDate.toTimestamp())
        XCTAssertTrue(observer.selections.isEmpty)
    }

    @MainActor
    func testClosingBackgroundTab_withFreshController_preservesGroupedSelectionWithoutAddingTab() async throws {
        let tabs = generateTabs(count: 2)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTab(tabs[1], to: groupID)
        manager.selectTab(tabs[1])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        XCTAssertEqual(controller.state.selectedGroupID, groupID)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[0]])

        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[1].tabUUID)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[1].tabUUID])
        XCTAssertEqual(manager.selectedTab?.groupID, groupID)
    }

    @MainActor
    func testClosingBackgroundTab_preservesAnExplicitTrayDestinationDuringIndexRepair() async throws {
        let tabs = generateTabs(count: 2)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let currentGroup = try groups.createGroup(title: "Browser")
        let destination = try groups.createGroup(title: "Tray")
        try groups.moveTab(tabs[1], to: currentGroup)
        manager.selectTab(tabs[1])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        _ = try groups.openGroup(destination, in: manager.windowUUID)
        controller.selectGroup(id: destination)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[0]])

        XCTAssertTrue(manager.selectedTab === tabs[1])
        XCTAssertEqual(controller.state.selectedGroupID, destination)
        XCTAssertEqual(manager.normalTabs.count, 1)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testClosingSelectedTab_withFreshController_selectsNeighborInItsGroup() async throws {
        let tabs = generateTabs(count: 3)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTabs([tabs[0], tabs[1]], to: groupID)
        manager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        XCTAssertEqual(controller.state.selectedGroupID, groupID)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[0]])

        XCTAssertTrue(manager.selectedTab === tabs[1])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[1].tabUUID, tabs[2].tabUUID])
        XCTAssertEqual(controller.state.selectedGroupID, groupID)
    }

    @MainActor
    func testClosingSelectedTab_withDifferentDestination_selectsNeighborInItsGroup() async throws {
        let tabs = generateTabs(count: 3)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let selectedGroup = try groups.createGroup(title: "Work")
        let otherGroup = try groups.createGroup(title: "Other")
        try groups.moveTabs([tabs[0], tabs[1]], to: selectedGroup)
        try groups.moveTab(tabs[2], to: otherGroup)
        manager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        controller.selectGroup(id: otherGroup)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[0]])

        XCTAssertTrue(manager.selectedTab === tabs[1])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[1].tabUUID, tabs[2].tabUUID])
        XCTAssertEqual(controller.state.selectedGroupID, selectedGroup)
    }

    @MainActor
    func testClosingBackgroundTab_withoutSelection_doesNotSelectOrAddTab() async throws {
        let tabs = generateTabs(count: 2)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)
        XCTAssertNil(manager.selectedTab)

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[0]])

        XCTAssertNil(manager.selectedTab)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[1].tabUUID])
        XCTAssertTrue(observer.selections.isEmpty)
        XCTAssertNil(tabs[1].webView)
    }

    @MainActor
    func testClosingActiveGroupTabSelectsAnotherTabInThatGroup() async throws {
        let tabs = generateTabs(count: 3)
        let (tabManager, groups) = try await createInMemoryManager(tabs: tabs)
        tabManager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: tabManager.windowUUID,
                                             tabManager: tabManager)
        let groupID = try XCTUnwrap(controller.createGroup(name: "Work",
                                                           tabIDs: [tabs[0].tabUUID, tabs[1].tabUUID],
                                                           normalTabIDs: tabs.map(\.tabUUID)))

        TabGroupsTabActions(controller: controller, tabManager: tabManager).closeTabs([tabs[0]])

        XCTAssertEqual(controller.state.selectedGroupID, groupID)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: tabManager.normalTabs.map(\.tabUUID)), [tabs[1].tabUUID])
        XCTAssertEqual(tabManager.selectedTab?.tabUUID, tabs[1].tabUUID)
    }

    @MainActor
    func testClosingAllTabsInGroupOpensBlankTabInGroup() async throws {
        let tabs = generateTabs(count: 2)
        let (tabManager, groups) = try await createInMemoryManager(tabs: tabs)
        tabManager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: tabManager.windowUUID,
                                             tabManager: tabManager)
        let groupID = try XCTUnwrap(controller.createGroup(name: "Work",
                                                           tabIDs: [tabs[0].tabUUID],
                                                           normalTabIDs: tabs.map(\.tabUUID)))
        let observer = TabSelectionObserver()
        tabManager.addDelegate(observer)

        TabGroupsTabActions(controller: controller, tabManager: tabManager).closeTabs([tabs[0]])

        let visibleIDs = controller.visibleTabIDs(normalTabIDs: tabManager.normalTabs.map(\.tabUUID))
        XCTAssertEqual(controller.state.selectedGroupID, groupID)
        XCTAssertEqual(visibleIDs.count, 1)
        XCTAssertEqual(tabManager.selectedTab?.tabUUID, visibleIDs.first)
        XCTAssertTrue(try XCTUnwrap(observer.selections.first).previous === tabs[0])
    }

    @MainActor
    func testClosingAllMobileTabsOpensBlankMobileTab() async throws {
        let tabs = generateTabs(count: 2)
        let (tabManager, groups) = try await createInMemoryManager(tabs: tabs)
        tabManager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: tabManager.windowUUID,
                                             tabManager: tabManager)
        controller.createGroup(name: "Work", tabIDs: [tabs[1].tabUUID], normalTabIDs: tabs.map(\.tabUUID))
        controller.selectGroup(id: nil)

        TabGroupsTabActions(controller: controller, tabManager: tabManager).closeTabs([tabs[0]])

        let visibleIDs = controller.visibleTabIDs(normalTabIDs: tabManager.normalTabs.map(\.tabUUID))
        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertEqual(visibleIDs.count, 1)
        XCTAssertEqual(tabManager.selectedTab?.tabUUID, visibleIDs.first)
    }

    @MainActor
    func testClosingAllNormalTabsCreatesOneBlankTab() async throws {
        let tabs = generateTabs(count: 2)
        let (tabManager, groups) = try await createInMemoryManager(tabs: tabs)
        tabManager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: tabManager.windowUUID,
                                             tabManager: tabManager)

        TabGroupsTabActions(controller: controller, tabManager: tabManager).closeTabs(tabs)

        XCTAssertEqual(tabManager.normalTabs.count, 1)
        XCTAssertEqual(tabManager.selectedTab?.tabUUID, tabManager.normalTabs.first?.tabUUID)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: tabManager.normalTabs.map(\.tabUUID)).count, 1)
    }

    @MainActor
    func testClosingGroupedTab_keepsNeighborLastUsedTimeWhenParentIsNotMostRecent() async throws {
        let tabs = generateTabs(count: 4)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let ids = tabs.map(\.tabUUID)
        _ = try XCTUnwrap(controller.createGroup(name: "Work", tabIDs: ids, normalTabIDs: ids))
        tabs[2].parent = tabs[0]
        manager.selectTab(tabs[2])
        tabs[0].lastExecutedTime = testDate.toTimestamp()
        tabs[1].lastExecutedTime = testDate.addingTimeInterval(60).toTimestamp()
        tabs[3].lastExecutedTime = testDate.addingTimeInterval(30).toTimestamp()
        let neighborLastUsed = tabs[3].lastExecutedTime

        TabGroupsTabActions(controller: controller, tabManager: manager).closeTabs([tabs[2]])

        XCTAssertTrue(manager.selectedTab === tabs[3])
        XCTAssertEqual(tabs[3].lastExecutedTime, neighborLastUsed)
    }

    @MainActor
    func testOpeningCurrentGroup_doesNotReselectTabOrChangeLastUsedTime() async throws {
        let tabs = generateTabs(count: 2)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let ids = tabs.map(\.tabUUID)
        let groupID = try XCTUnwrap(controller.createGroup(name: "Work", tabIDs: ids, normalTabIDs: ids))
        manager.selectTab(tabs[1])
        tabs[1].lastExecutedTime = testDate.toTimestamp()
        controller.selectGroup(id: nil)
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        _ = try await TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(groupID)

        XCTAssertEqual(controller.state.selectedGroupID, groupID)
        XCTAssertTrue(manager.selectedTab === tabs[1])
        XCTAssertEqual(tabs[1].lastExecutedTime, testDate.toTimestamp())
        XCTAssertTrue(observer.selections.isEmpty)
    }

    @MainActor
    func testMovingActiveTabSwitchesDestinationAndKeepsItSelected() async throws {
        let tabs = generateTabs(count: 2)
        let (tabManager, groups) = try await createInMemoryManager(tabs: tabs)
        tabManager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: tabManager.windowUUID,
                                             tabManager: tabManager)
        let groupID = try XCTUnwrap(controller.createGroup(name: "Work", normalTabIDs: tabs.map(\.tabUUID)))
        controller.selectGroup(id: nil)

        TabGroupsTabActions(controller: controller, tabManager: tabManager).moveTab(tabs[0].tabUUID, to: groupID)

        XCTAssertEqual(controller.state.selectedGroupID, groupID)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: tabManager.normalTabs.map(\.tabUUID)), [tabs[0].tabUUID])
        XCTAssertEqual(tabManager.selectedTab?.tabUUID, tabs[0].tabUUID)
    }
    @MainActor
    func testOpeningGroupWithoutSelectingTabPreservesPrivateTabsAndSelection() async throws {
        mockProfile.prefs.setBool(true, forKey: PrefsKeys.Settings.closePrivateTabs)
        let normalTabs = generateTabs(count: 2)
        let privateTab = try XCTUnwrap(generateTabs(ofType: .privateAny, count: 1).first)
        let (manager, groups) = try await createInMemoryManager(tabs: normalTabs + [privateTab])
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTab(normalTabs[0], to: groupID)
        manager.selectTab(privateTab)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        controller.selectGroup(id: nil)
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        _ = try await TabGroupsTabActions(controller: controller, tabManager: manager)
            .openGroup(groupID, selectingTab: false)

        XCTAssertTrue(manager.selectedTab === privateTab)
        XCTAssertEqual(manager.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), normalTabs.map(\.tabUUID))
        XCTAssertEqual(controller.state.selectedGroupID, groupID)
        XCTAssertTrue(observer.selections.isEmpty)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testOpeningGroupAfterSelectionChangesPreservesLatestSelection() async throws {
        let group = TabGroup(title: "Saved")
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        await mockGroupStorage.suspendNextLoad()
        let tabs = generateTabs(count: 2)
        let groups = TabGroupManager(storage: mockGroupStorage)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        manager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let actions = TabGroupsTabActions(controller: controller, tabManager: manager)
        let opening = Task { try await actions.openGroup(group.id) }
        await mockGroupStorage.waitUntilLoading()
        manager.selectTab(tabs[1])
        manager.selectTab(tabs[0])
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        await mockGroupStorage.resumeLoad()
        _ = try await opening.value

        XCTAssertTrue(manager.selectedTab === tabs[0])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), tabs.map(\.tabUUID))
        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertTrue(observer.selections.isEmpty)
    }

    @MainActor
    func testOpeningGroupDoesNotCancelForMembershipHydration() async throws {
        let tabs = generateTabs(count: 1)
        let current = TabGroup(title: "Current", tabIDs: tabs.map(\.tabUUID))
        let destination = TabGroup(title: "Destination")
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [current, destination]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        manager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        XCTAssertNil(tabs[0].groupID)

        _ = try await TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(destination.id)

        XCTAssertEqual(tabs[0].groupID, current.id)
        XCTAssertEqual(controller.state.selectedGroupID, destination.id)
        XCTAssertEqual(manager.selectedTab?.groupID, destination.id)
        XCTAssertEqual(manager.normalTabs.count, 2)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testOpeningGroupOutOfOrderPreservesLatestPrivateTrayDestination() async throws {
        mockProfile.prefs.setBool(true, forKey: PrefsKeys.Settings.closePrivateTabs)
        let data = getMockTabData(count: 1)
        let sourceWindow = UUID()
        mockTabStore.windowDataByUUID[sourceWindow] = WindowData(id: sourceWindow,
                                                                 activeTabId: data[0].id,
                                                                 tabData: data)
        let group = TabGroup(title: "Saved", tabIDs: [data[0].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let normalTab = try XCTUnwrap(generateTabs(count: 1).first)
        let privateTab = try XCTUnwrap(generateTabs(ofType: .privateAny, count: 1).first)
        let manager = createSubject(tabs: [normalTab, privateTab], groupManager: groups)
        manager.selectTab(privateTab)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let actions = TabGroupsTabActions(controller: controller, tabManager: manager)
        let moving = expectation(description: "Saved group restoration started")
        mockTabStore.suspendMoveTabs = true
        mockTabStore.onMoveTabs = { moving.fulfill() }
        let first = Task { try await actions.openGroup(group.id, selectingTab: false) }
        await fulfillment(of: [moving], timeout: 5)

        _ = try await actions.openGroup(nil, selectingTab: false)
        mockTabStore.resumeMoveTabs()
        _ = try await first.value

        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertTrue(manager.selectedTab === privateTab)
        XCTAssertEqual(manager.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [normalTab.tabUUID, data[0].id.uuidString])
    }

    @MainActor
    func testStaleForeignGroupOpenDoesNotRequestWindowActivation() async throws {
        for disablesFeature in [false, true] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
            let foreignWindow = UUID()
            let foreignTab = Tab(profile: mockProfile, windowUUID: foreignWindow)
            let group = TabGroup(title: "Elsewhere", tabIDs: [foreignTab.tabUUID])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            await mockGroupStorage.suspendNextLoad()
            let groups = TabGroupManager(storage: mockGroupStorage)
            let foreign = createSubject(tabs: [foreignTab], windowUUID: foreignWindow, groupManager: groups)
            let windows: WindowManager = AppContainer.shared.resolve()
            windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: foreign), uuid: foreignWindow)
            defer { windows.windowWillClose(uuid: foreignWindow) }
            let tabs = generateTabs(count: 2)
            let manager = createSubject(tabs: tabs, groupManager: groups)
            manager.selectTab(tabs[0])
            let controller = TabGroupsController(groupManager: groups,
                                                 windowUUID: manager.windowUUID,
                                                 tabManager: manager)
            let actions = TabGroupsTabActions(controller: controller, tabManager: manager)
            let opening = Task { try await actions.openGroup(group.id) }
            await mockGroupStorage.waitUntilLoading()
            if disablesFeature {
                FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
            } else {
                manager.selectTab(tabs[1])
            }
            let observer = TabSelectionObserver()
            manager.addDelegate(observer)

            await mockGroupStorage.resumeLoad()
            let host = try await opening.value

            XCTAssertEqual(host, manager.windowUUID)
            XCTAssertEqual(groups.activeWindow(for: group.id), foreignWindow)
            XCTAssertTrue(manager.selectedTab === tabs[disablesFeature ? 0 : 1])
            XCTAssertNil(controller.state.selectedGroupID)
            XCTAssertTrue(observer.selections.isEmpty)
        }
    }

    @MainActor
    func testOpeningGroupAfterFeatureIsDisabledDoesNotSelectOrAddTab() async throws {
        let group = TabGroup(title: "Saved")
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        await mockGroupStorage.suspendNextLoad()
        let tabs = generateTabs(count: 1)
        let groups = TabGroupManager(storage: mockGroupStorage)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        manager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let actions = TabGroupsTabActions(controller: controller, tabManager: manager)
        let opening = Task { try await actions.openGroup(group.id) }
        await mockGroupStorage.waitUntilLoading()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        await mockGroupStorage.resumeLoad()
        _ = try await opening.value

        XCTAssertTrue(manager.selectedTab === tabs[0])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), tabs.map(\.tabUUID))
        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertTrue(observer.selections.isEmpty)
    }

    @MainActor
    func testOpeningGroupSelectsItsExistingTabs() async throws {
        let tabs = generateTabs(count: 2)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let id = try XCTUnwrap(controller.createGroup(name: "Saved",
                                                      tabIDs: [tabs[0].tabUUID],
                                                      normalTabIDs: tabs.map(\.tabUUID)))
        controller.selectGroup(id: nil)
        let host = try await TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(id)
        XCTAssertEqual(host, manager.windowUUID)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), tabs.map(\.tabUUID))
        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[0].tabUUID)
        XCTAssertEqual(controller.state.selectedGroupID, id)
        XCTAssertEqual(manager.normalTabs.filter { $0.groupID == id }.map(\.tabUUID), [tabs[0].tabUUID])
    }

    @MainActor
    func testOpeningGroup_withRememberedSelection_doesNotSelectOrLoadFirstTab() async throws {
        let tabs = generateTabs(count: 3)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let ids = tabs.map(\.tabUUID)
        let groupID = try XCTUnwrap(controller.createGroup(name: "Work",
                                                           tabIDs: [ids[0], ids[1]],
                                                           normalTabIDs: ids))
        controller.recordSelectedTab(ids[1], normalTabIDs: ids)
        controller.selectGroup(id: nil)
        manager.selectTab(tabs[2])
        let firstTabLastUsed = tabs[0].lastExecutedTime
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)
        XCTAssertNil(tabs[0].webView)

        _ = try await TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(groupID)

        XCTAssertEqual(manager.selectedTab?.tabUUID, ids[1])
        XCTAssertNil(tabs[0].webView)
        XCTAssertEqual(tabs[0].lastExecutedTime, firstTabLastUsed)
        XCTAssertEqual(observer.selections.count, 1)
        XCTAssertTrue(try XCTUnwrap(observer.selections.first).selected === tabs[1])
        XCTAssertTrue(try XCTUnwrap(observer.selections.first).previous === tabs[2])
    }

    @MainActor
    func testOpeningRestoredEmptyGroupCreatesAndSelectsTabInGroup() async throws {
        let group = TabGroup(title: "Saved")
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let tabs = generateTabs(count: 1)
        let groups = TabGroupManager(storage: mockGroupStorage)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        manager.selectTab(tabs[0])
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)

        let host = try await TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(group.id)

        XCTAssertEqual(host, manager.windowUUID)
        XCTAssertEqual(controller.state.selectedGroupID, group.id)
        XCTAssertEqual(manager.selectedTab?.groupID, group.id)
        XCTAssertEqual(manager.normalTabs.count, 2)
    }

    @MainActor
    func testOpeningUngroupedDestinationWithNoTabsCreatesAndSelectsUngroupedTab() async throws {
        let tabs = generateTabs(count: 1)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let group = try XCTUnwrap(controller.createGroup(name: "Work",
                                                         tabIDs: tabs.map(\.tabUUID),
                                                         normalTabIDs: tabs.map(\.tabUUID)))
        manager.selectTab(tabs[0])

        _ = try await TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(nil)

        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertNotNil(manager.selectedTab)
        XCTAssertNil(manager.selectedTab?.groupID)
        XCTAssertNotEqual(manager.selectedTab?.tabUUID, tabs[0].tabUUID)
        XCTAssertEqual(groups.tabIDs(in: group), [tabs[0].tabUUID])
    }

    @MainActor
    func testOpeningUngroupedDestinationRestoresRememberedSelection() async throws {
        let tabs = generateTabs(count: 3)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let ids = tabs.map(\.tabUUID)
        controller.recordSelectedTab(ids[2], normalTabIDs: ids)
        _ = try XCTUnwrap(controller.createGroup(name: "Work", tabIDs: [ids[0]], normalTabIDs: ids))
        manager.selectTab(tabs[0])

        _ = try await TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(nil)

        XCTAssertEqual(manager.selectedTab?.tabUUID, ids[2])
    }

    @MainActor
    func testOpeningGroupInAnotherWindowPreservesCurrentDestination() async throws {
        let tabs = generateTabs(count: 2)
        let (manager, groups) = try await createInMemoryManager(tabs: tabs)
        let controller = TabGroupsController(groupManager: groups,
                                             windowUUID: manager.windowUUID,
                                             tabManager: manager)
        let id = try XCTUnwrap(controller.createGroup(name: "Work",
                                                      tabIDs: [tabs[0].tabUUID],
                                                      normalTabIDs: tabs.map(\.tabUUID)))
        let other = createSubject(windowUUID: UUID(), groupManager: groups)
        let otherController = TabGroupsController(groupManager: groups,
                                                  windowUUID: other.windowUUID,
                                                  tabManager: other)
        let host = try await TabGroupsTabActions(controller: otherController, tabManager: other).openGroup(id)
        XCTAssertEqual(host, manager.windowUUID)
        XCTAssertNil(otherController.state.selectedGroupID)
        XCTAssertTrue(other.normalTabs.isEmpty)
        XCTAssertEqual(controller.state.selectedGroupID, id)
    }
}

final class TabGroupsBrowserActionsTests: TabManagerTestsBase {
    @MainActor private lazy var navigationDelegate = TabActionsNavigationDelegate()

    override func setUp() async throws {
        try await super.setUp()
        await DependencyHelperMock().bootstrapDependencies()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        await MainActor.run {
            StoreTestUtilityHelper.setupStore(with: MockStoreForMiddleware(state: AppState()))
        }
    }

    override func tearDown() async throws {
        await MainActor.run {
            TabGroupsSessionStore.removeController(for: .XCTestDefaultUUID)
            StoreTestUtilityHelper.resetStore()
        }
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @MainActor
    func testCloseKeyCommandKeepsSelectionInGroupOnlyWhenEnabled() async throws {
        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            let (manager, groups) = try await createGroupedManager()
            let tabs = manager.tabs
            let browser = createBrowser(tabManager: manager)
            let observer = TabSelectionObserver()
            manager.addDelegate(observer)

            browser.closeTabKeyCommand()

            XCTAssertTrue(manager.selectedTab === tabs[enabled ? 2 : 1])
            XCTAssertNotNil(manager.selectedTab?.webView)
            XCTAssertEqual(observer.selections.count, 1)
            XCTAssertTrue(try XCTUnwrap(observer.selections.first).previous === tabs[0])
            try await groups.savePendingChanges()
            TabGroupsSessionStore.removeController(for: manager.windowUUID)
        }
    }

    @MainActor
    func testTopTabCloseKeepsSelectionInGroupOnlyWhenEnabled() async throws {
        let savedOrder = TabDisplayOrder.defaults.object(forKey: PrefsKeys.KeyTabDisplayOrder)
        defer { TabDisplayOrder.defaults.set(savedOrder, forKey: PrefsKeys.KeyTabDisplayOrder) }
        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            let (manager, groups) = try await createGroupedManager()
            let tabs = manager.tabs
            let displayer = TabActionsTopTabDisplayer()
            let display = TopTabDisplayManager(
                collectionView: UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout()),
                tabManager: manager,
                tabDisplayer: displayer,
                reuseID: "Tab",
                profile: mockProfile)
            manager.removeDelegate(display, completion: nil)

            display.performCloseAction(for: tabs[0])

            XCTAssertTrue(manager.selectedTab === tabs[enabled ? 2 : 1])
            XCTAssertNotNil(manager.selectedTab?.webView)
            try await groups.savePendingChanges()
            TabGroupsSessionStore.removeController(for: manager.windowUUID)
        }
    }

    @MainActor
    func testKeyboardTabSelectionUsesCurrentGroupOnlyWhenEnabled() async throws {
        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            let (manager, groups) = try await createGroupedManager()
            let tabs = manager.tabs
            let browser = createBrowser(tabManager: manager)

            browser.nextTabKeyCommand()
            XCTAssertTrue(manager.selectedTab === tabs[enabled ? 2 : 1])
            browser.previousTabKeyCommand()
            XCTAssertTrue(manager.selectedTab === tabs[0])
            browser.previousTabKeyCommand()
            XCTAssertTrue(manager.selectedTab === tabs[enabled ? 2 : 3])
            browser.selectFirstTab()
            XCTAssertTrue(manager.selectedTab === tabs[0])
            browser.selectLastTab()
            XCTAssertTrue(manager.selectedTab === tabs[enabled ? 2 : 3])
            try await groups.savePendingChanges()
        }
    }

    @MainActor
    func testKeyboardTabSelectionAndCloseKeepPrivateBehavior() async throws {
        let privateTabs = generateTabs(ofType: .privateAny, count: 2)
        let normalTab = try XCTUnwrap(generateTabs(count: 1).first)
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let manager = createSubject(tabs: [privateTabs[0], normalTab, privateTabs[1]], groupManager: groups)
        manager.selectTab(privateTabs[0])
        let browser = createBrowser(tabManager: manager)

        browser.nextTabKeyCommand()
        XCTAssertTrue(manager.selectedTab === privateTabs[1])
        browser.previousTabKeyCommand()
        XCTAssertTrue(manager.selectedTab === privateTabs[0])
        browser.selectLastTab()
        XCTAssertTrue(manager.selectedTab === privateTabs[1])
        browser.closeTabKeyCommand()
        XCTAssertTrue(manager.selectedTab === privateTabs[0])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [normalTab.tabUUID])
    }

    @MainActor
    func testUndoCloseKeyCommandInheritsCurrentGroupOnlyWhenEnabled() async throws {
        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            let (manager, groups) = try await createGroupedManager()
            let tabs = manager.tabs
            let browser = createBrowser(tabManager: manager)
            let url = URL(string: "https://example.com/closed-tab")!
            mockProfile.recentlyClosedTabs.addTab(url, title: "Closed", lastExecutedTime: nil)

            browser.undoLastTabClosedKeyCommand()

            let restored = try XCTUnwrap(manager.selectedTab)
            XCTAssertEqual(restored.url, url)
            XCTAssertEqual(restored.groupID, enabled ? tabs[0].groupID : nil)
            XCTAssertNotEqual(restored.tabUUID, tabs[0].tabUUID)
            try await groups.savePendingChanges()
        }
    }

    @MainActor
    func testJavaScriptCloseKeepsSelectionInGroup() async throws {
        let (manager, groups) = try await createGroupedManager()
        let tabs = manager.tabs
        let browser = createBrowser(tabManager: manager)
        let selected = expectation(description: "Replacement selected")
        let observer = TabSelectionObserver()
        observer.onSelection = { selected.fulfill() }
        manager.addDelegate(observer)
        let webView = try XCTUnwrap(tabs[0].webView)

        browser.webViewDidClose(webView)
        await fulfillment(of: [selected], timeout: 5)

        XCTAssertTrue(manager.selectedTab === tabs[2])
        XCTAssertNotNil(tabs[2].webView)
        XCTAssertEqual(observer.selections.count, 1)
        XCTAssertTrue(try XCTUnwrap(observer.selections.first).previous === tabs[0])
        try await groups.savePendingChanges()
    }

    @MainActor
    private func createGroupedManager(file: StaticString = #filePath,
                                      line: UInt = #line) async throws -> (TabManagerImplementation, TabGroupManager) {
        let tabs = generateTabs(count: 4)
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let manager = createSubject(tabs: tabs, groupManager: groups, file: file, line: line)
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTabs([tabs[0], tabs[2]], to: groupID)
        manager.selectTab(tabs[0])
        return (manager, groups)
    }

    @MainActor
    private func createBrowser(tabManager: TabManagerImplementation,
                               file: StaticString = #filePath,
                               line: UInt = #line) -> BrowserViewController {
        let browser = BrowserViewController(profile: mockProfile, tabManager: tabManager, themeManager: mockThemeManager)
        tabManager.removeDelegate(browser, completion: nil)
        tabManager.setNavigationDelegate(navigationDelegate)
        trackForMemoryLeaks(browser, file: file, line: line)
        return browser
    }
}

@MainActor
private final class TabActionsNavigationDelegate: NSObject, WKNavigationDelegate {}

@MainActor
private final class TabActionsTopTabDisplayer: TabDisplayerDelegate {
    var tabCellIdentifier = "Tab"
    func focusSelectedTab() {}
    func cellFactory(for cell: UICollectionViewCell, using tab: Tab) -> UICollectionViewCell { cell }
}

@MainActor
private final class TabSelectionObserver: TabManagerDelegate {
    struct Selection {
        let selected: Tab
        let previous: Tab?
    }

    private(set) var selections: [Selection] = []
    var onSelection: (() -> Void)?

    func tabManager(_ tabManager: TabManager,
                    didSelectedTabChange selectedTab: Tab,
                    previousTab: Tab?,
                    isRestoring: Bool) {
        selections.append(Selection(selected: selectedTab, previous: previousTab))
        onSelection?()
    }
}
