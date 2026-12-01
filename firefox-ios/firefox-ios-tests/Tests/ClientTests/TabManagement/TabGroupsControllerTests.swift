// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import TabDataStore
import XCTest
@testable import Client

final class TabGroupsControllerTests: TabManagerTestsBase {
    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @MainActor
    private func fixture() async throws -> (TabManagerImplementation, TabGroupsController) {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let tabs = generateTabs(count: 3)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let controller = TabGroupsController(groupManager: groups, windowUUID: manager.windowUUID, tabManager: manager)
        return (manager, controller)
    }

    @MainActor
    func testMembershipUsesDurableManagerAndLiveTabGroupID() async throws {
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        let first = try XCTUnwrap(controller.createGroup(name: "First", tabIDs: [ids[0]], normalTabIDs: ids))
        let second = try XCTUnwrap(controller.createGroup(name: "Second", normalTabIDs: ids))
        controller.moveTabs([ids[0], ids[0]], to: second, normalTabIDs: ids)
        XCTAssertEqual(groups.tabIDs(in: first), [])
        XCTAssertEqual(tabs[0].groupID, second)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: ids), [ids[0]])
        controller.assignTab(ids[0], to: nil, normalTabIDs: ids)
        controller.selectGroup(id: nil)
        XCTAssertNil(tabs[0].groupID)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: ids), ids)
    }

    @MainActor
    func testSwitchingDestinationsPreservesGroupMembershipAndTabs() async throws {
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        let id = try XCTUnwrap(controller.createGroup(name: "Saved", tabIDs: [ids[0]], normalTabIDs: ids))
        controller.selectGroup(id: nil)
        controller.reconcile(normalTabIDs: manager.normalTabs.map(\.tabUUID))
        XCTAssertEqual(groups.tabIDs(in: id), [ids[0]])
        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), ids)
        _ = try await manager.openTabGroup(id)
        controller.selectGroup(id: id)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: manager.normalTabs.map(\.tabUUID)), [ids[0]])
    }

    @MainActor
    func testUngroupPreservesTabsAndDeleteRemovesThem() async throws {
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        let id = try XCTUnwrap(controller.createGroup(name: "First", tabIDs: [ids[0]], normalTabIDs: ids))
        controller.ungroup(id: id)
        XCTAssertEqual(manager.normalTabs.count, 3)
        XCTAssertNil(tabs[0].groupID)
        let deleted = try XCTUnwrap(controller.createGroup(name: "Second", tabIDs: [ids[0]], normalTabIDs: ids))
        await controller.deleteGroup(id: deleted)
        XCTAssertFalse(manager.normalTabs.contains { $0.tabUUID == ids[0] })
        XCTAssertTrue(groups.groups.isEmpty)
    }

    @MainActor
    func testUpdateGroup_persistsIconColorAndOrder() async throws {
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        _ = try XCTUnwrap(controller.createGroup(name: "First", normalTabIDs: []))
        let second = try XCTUnwrap(controller.createGroup(name: "Second", normalTabIDs: []))
        let color = CodableColor(red: 0.20, green: 0.62, blue: 0.32)
        controller.updateGroup(id: second, name: " Work ", icon: .sfSymbol("bag.fill"), color: color)
        try await groups.savePendingChanges()
        let restored = TabGroupManager(storage: mockGroupStorage)
        try await restored.restore()
        XCTAssertEqual(restored.groups.map(\.title), ["First", "Work"])
        XCTAssertEqual(restored.groups.last?.icon, .sfSymbol("bag.fill"))
        XCTAssertEqual(restored.groups.last?.color, color)
    }

    @MainActor
    func testInvalidNameAndPrivateMembershipAreRejected() async throws {
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let tabs = manager.normalTabs
        XCTAssertNil(controller.createGroup(name: "  ", normalTabIDs: []))
        let privateTab = manager.addTab(nil, isPrivate: true)
        let id = try XCTUnwrap(controller.createGroup(name: "Work",
                                                      tabIDs: [privateTab.tabUUID],
                                                      normalTabIDs: tabs.map(\.tabUUID)))
        XCTAssertTrue(groups.tabIDs(in: id).isEmpty)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testSelectionRemainsLocalAndAnotherWindowCannotTakeGroup() async throws {
        let (manager, first) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let tabs = manager.normalTabs
        let secondManager = createSubject(windowUUID: UUID(), groupManager: groups)
        let second = TabGroupsController(groupManager: groups,
                                         windowUUID: secondManager.windowUUID,
                                         tabManager: secondManager)
        let id = try XCTUnwrap(first.createGroup(name: "Work",
                                                 tabIDs: [tabs[0].tabUUID],
                                                 normalTabIDs: tabs.map(\.tabUUID)))
        let host = try await secondManager.openTabGroup(id)
        second.selectGroup(id: id)
        XCTAssertEqual(host, manager.windowUUID)
        XCTAssertNil(second.state.selectedGroupID)
        XCTAssertEqual(first.state.selectedGroupID, id)
        XCTAssertEqual(second.state.groups, first.state.groups)
        XCTAssertTrue(secondManager.normalTabs.isEmpty)
    }

    @MainActor
    func testBulkMoveRejectsAnotherWindowWithoutPartialMembershipChange() async throws {
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        let source = try XCTUnwrap(controller.createGroup(name: "Source", tabIDs: [ids[0]], normalTabIDs: ids))
        let destination = try groups.createGroup(title: "Elsewhere")
        _ = try groups.openGroup(destination, in: UUID())
        controller.moveTabs([ids[0], ids[1]], to: destination, normalTabIDs: ids)
        XCTAssertEqual(tabs[0].groupID, source)
        XCTAssertNil(tabs[1].groupID)
        XCTAssertEqual(controller.state.selectedGroupID, source)
    }

    @MainActor
    func testMoveAvailabilityAllowsUngroupedLocalAndEmptyUnownedGroups() async throws {
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let ids = manager.normalTabs.map(\.tabUUID)
        let local = try XCTUnwrap(controller.createGroup(name: "Local", tabIDs: [ids[0]], normalTabIDs: ids))
        let empty = try groups.createGroup(title: "Empty")

        XCTAssertTrue(controller.canMoveTabs(to: nil))
        XCTAssertTrue(controller.canMoveTabs(to: local))
        XCTAssertTrue(controller.canMoveTabs(to: empty))
        XCTAssertFalse(controller.canMoveTabs(to: UUID()))
    }

    @MainActor
    func testMoveAvailabilityTracksEmptyGroupWindowOwnership() async throws {
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let group = try groups.createGroup(title: "Elsewhere")
        let otherWindow = UUID()
        _ = try groups.openGroup(group, in: otherWindow)
        XCTAssertFalse(controller.canMoveTabs(to: group))

        groups.closeWindow(otherWindow)
        XCTAssertTrue(controller.canMoveTabs(to: group))

        try groups.deleteGroup(group)
        XCTAssertFalse(controller.canMoveTabs(to: group))
    }

    @MainActor
    func testMoveAvailabilityRejectsUnownedGroupWhoseTabsHaveNotRestored() async throws {
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let ids = manager.normalTabs.map(\.tabUUID)
        let group = try XCTUnwrap(controller.createGroup(name: "Saved", tabIDs: [ids[0]], normalTabIDs: ids))
        groups.closeWindow(manager.windowUUID)

        XCTAssertNil(groups.activeWindow(for: group))
        XCTAssertFalse(controller.canMoveTabs(to: group))
        XCTAssertEqual(groups.tabIDs(in: group), [ids[0]])
    }

    @MainActor
    func testInitialization_followsAlreadySelectedNormalGroup() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let manager = createSubject(groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        let tab = manager.addTab(zombie: true, groupID: groupID)
        manager.selectTab(tab)

        let controller = try createController(for: manager)

        XCTAssertEqual(controller.state.selectedGroupID, groupID)
        XCTAssertEqual(controller.preferredTabID(normalTabIDs: [tab.tabUUID]), tab.tabUUID)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testInitialization_whilePrivate_followsTheMostRecentNormalGroupAfterAdmission() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let manager = createSubject(groupManager: groups)
        let normal = manager.addTab(zombie: true)
        let older = manager.addTab(zombie: true)
        normal.lastExecutedTime = 20
        older.lastExecutedTime = 10
        let privateTab = manager.addTab(zombie: true, isPrivate: true)
        manager.selectTab(privateTab)
        let group = TabGroup(title: "Last normal group", tabIDs: [normal.tabUUID])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let controller = try createController(for: manager)

        try await manager.restoreTabGroupMembership()

        XCTAssertEqual(controller.state.selectedGroupID, group.id)
        XCTAssertTrue(manager.selectedTab === privateTab)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testBrowserSelection_followsNormalGroupsAndPreservesContextDuringPrivateBrowsing() async throws {
        mockProfile.prefs.setBool(false, forKey: PrefsKeys.Settings.closePrivateTabs)
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let manager = createSubject(groupManager: groups)
        let firstGroup = try groups.createGroup(title: "Work")
        let secondGroup = try groups.createGroup(title: "Home")
        let first = manager.addTab(zombie: true, groupID: firstGroup)
        let second = manager.addTab(zombie: true, groupID: secondGroup)
        let privateTab = manager.addTab(zombie: true, isPrivate: true)
        let controller = try createController(for: manager)

        manager.selectTab(first)
        XCTAssertEqual(controller.state.selectedGroupID, firstGroup)
        manager.selectTab(privateTab)
        XCTAssertEqual(controller.state.selectedGroupID, firstGroup)
        manager.selectTab(second)
        XCTAssertEqual(controller.state.selectedGroupID, secondGroup)
        try groups.moveTab(second, to: firstGroup)
        XCTAssertEqual(controller.state.selectedGroupID, firstGroup)
        try groups.moveTab(second, to: nil)
        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertNil(privateTab.groupID)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testExplicitDestination_survivesMetadataChangesUntilItsTabIsSelected() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let manager = createSubject(groupManager: groups)
        let currentGroup = try groups.createGroup(title: "Current")
        let destination = try groups.createGroup(title: "Empty")
        let selected = manager.addTab(zombie: true, groupID: currentGroup)
        manager.selectTab(selected)
        let controller = try createController(for: manager)
        _ = try groups.openGroup(destination, in: manager.windowUUID)
        controller.selectGroup(id: destination)

        try groups.updateGroup(currentGroup,
                               title: "Renamed",
                               color: TabGroup.defaultColor,
                               icon: TabGroup.defaultIcon)

        XCTAssertEqual(controller.state.selectedGroupID, destination)
        XCTAssertTrue(manager.selectedTab === selected)
        _ = try await TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(destination)
        XCTAssertEqual(controller.state.selectedGroupID, destination)
        XCTAssertEqual(manager.selectedTab?.groupID, destination)
        XCTAssertEqual(manager.normalTabs.count, 2)
        controller.selectGroup(id: nil)
        _ = try await TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(destination)
        let selectedDestinationTab = try XCTUnwrap(manager.selectedTab)
        try groups.moveTab(selectedDestinationTab, to: currentGroup)
        XCTAssertEqual(controller.state.selectedGroupID, currentGroup)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testColdRestore_updatesControllerCreatedBeforeTheSelectedGroupedTab() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 2)
            let group = TabGroup(title: "Stored", tabIDs: [data[1].id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let manager = createSubject(windowUUID: UUID(), groupManager: groups)
            let controller = try createController(for: manager)
            let window = WindowData(id: manager.windowUUID, activeTabId: data[1].id, tabData: data)
            mockTabStore.resetMockTabWindowUUIDs()
            mockTabStore.injectMockTabWindowUUID(window.id)
            mockTabStore.fetchTabWindowData = window
            mockTabStore.windowDataByUUID = [window.id: window]
            let restored = expectation(description: "Selected grouped tab restored")
            AppEventQueue.wait(for: .tabRestoration(window.id)) { restored.fulfill() }

            manager.restoreTabs()
            await fulfillment(of: [restored], timeout: 10)

            XCTAssertEqual(manager.selectedTab?.tabUUID, data[1].id.uuidString)
            XCTAssertEqual(controller.state.selectedGroupID, group.id)
            XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: manager.normalTabs.map(\.tabUUID)), group.tabIDs)
            for tab in manager.tabs { await tab.close() }
        }
    }

    @MainActor
    func testMembershipAdmission_afterGroupLoadRecovery_updatesExistingSelection() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let manager = createSubject(groupManager: groups)
        let tab = manager.addTab(zombie: true)
        manager.selectTab(tab)
        let controller = try createController(for: manager)
        let group = TabGroup(title: "Recovered", tabIDs: [tab.tabUUID])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        var notifiedSelection: TabGroupID?
        controller.onChange = { notifiedSelection = $0.selectedGroupID }

        try await manager.restoreTabGroupMembership()

        XCTAssertEqual(tab.groupID, group.id)
        XCTAssertEqual(controller.state.selectedGroupID, group.id)
        XCTAssertEqual(notifiedSelection, group.id)
        XCTAssertTrue(manager.selectedTab === tab)
    }

    @MainActor
    func testSelectionObservation_withFlagDisabled_doesNotChangeGroupContext() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let manager = createSubject(groupManager: groups)
        let group = try groups.createGroup(title: "Work")
        let tab = manager.addTab(zombie: true, groupID: group)
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        let controller = try createController(for: manager)
        manager.selectTab(tab)

        XCTAssertNil(controller.state.selectedGroupID)
        try await groups.savePendingChanges()
    }

    @MainActor
    private func createController(for manager: TabManagerImplementation,
                                  file: StaticString = #filePath,
                                  line: UInt = #line) throws -> TabGroupsController {
        let groups = try XCTUnwrap(manager.tabGroupManager, file: file, line: line)
        let controller = TabGroupsController(groupManager: groups, windowUUID: manager.windowUUID, tabManager: manager)
        trackForMemoryLeaks(controller, file: file, line: line)
        return controller
    }
}
