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
        let groups = TabGroupManager()
        groups.load([])
        let tabs = generateTabs(count: 3)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let controller = TabGroupsController(groupManager: groups, windowUUID: manager.windowUUID, tabManager: manager)
        return (manager, controller)
    }

    @MainActor
    func testMembershipUsesDurableManagerAndLiveTabGroupID() async throws {
        let (manager, controller) = try await fixture()
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        let first = try XCTUnwrap(controller.createGroup(name: "First", tabIDs: [ids[0]], normalTabIDs: ids))
        let second = try XCTUnwrap(controller.createGroup(name: "Second", normalTabIDs: ids))
        controller.moveTabs([ids[0], ids[0]], to: second, normalTabIDs: ids)
        XCTAssertEqual(manager.memberIDs(of: first), [])
        XCTAssertEqual(tabs[0].groupID, second)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: ids), [ids[0]])
        controller.assignTab(ids[0], to: nil, normalTabIDs: ids)
        controller.selectGroup(id: nil)
        XCTAssertNil(tabs[0].groupID)
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: ids), ids)
    }

    @MainActor
    func testCreatingGroupWithTabs_savesTheGroupAndTheTabRecords() async throws {
        let (manager, controller) = try await fixture()
        manager.tabRestoreHasFinished = true
        let ids = manager.normalTabs.map(\.tabUUID)
        let saved = expectation(description: "Membership is saved")
        saved.assertForOverFulfill = false
        mockTabStore.onSave = { window in
            if window.tabData.first?.groupID != nil { saved.fulfill() }
        }

        let id = try XCTUnwrap(controller.createGroup(name: "Work", tabIDs: [ids[0]], normalTabIDs: ids))
        await fulfillment(of: [saved], timeout: 5)

        XCTAssertEqual(mockTabStore.saveWindowData?.tabData.map(\.groupID), [id, nil, nil])
        XCTAssertEqual(mockTabStore.saveWindowData?.tabGroupData.map(\.id), [id])
    }

    @MainActor
    func testAssigningTabs_withoutMultiWindow_leavesOtherWindowsGroupsAlone() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: false) }
        let (manager, controller) = try await fixture()
        let groups = try XCTUnwrap(manager.tabGroupManager)
        let ids = manager.normalTabs.map(\.tabUUID)
        let other = openOtherWindow(tabs: [])
        let otherGroups = try XCTUnwrap(other.tabGroupManager)
        let otherController = TabGroupsController(groupManager: otherGroups,
                                                  windowUUID: other.windowUUID,
                                                  tabManager: other)
        let group = try groups.createGroup(title: "Work")
        var otherUpdates = 0
        otherController.onChange = { _ in otherUpdates += 1 }

        controller.assignTab(ids[0], to: group, normalTabIDs: ids)

        XCTAssertEqual(otherUpdates, 0)
        XCTAssertEqual(controller.state.groups.map(\.id), [group])
        XCTAssertTrue(otherController.state.groups.isEmpty)
        XCTAssertFalse(otherGroups.containsGroup(group))
    }

    @MainActor
    func testMultiWindow_listsOtherWindowsGroupsButOnlyTheirWindowCanShowThem() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: true) }
        let (manager, controller) = try await fixture()
        let ids = manager.normalTabs.map(\.tabUUID)
        registerWindow(manager)
        let other = openOtherWindow(tabs: [])
        let otherController = TabGroupsController(groupManager: try XCTUnwrap(other.tabGroupManager),
                                                  windowUUID: other.windowUUID,
                                                  tabManager: other)
        var otherUpdates = 0
        otherController.onChange = { _ in otherUpdates += 1 }
        let group = try XCTUnwrap(controller.createGroup(name: "Work", tabIDs: [ids[0]], normalTabIDs: ids))

        otherController.selectGroup(id: group)

        XCTAssertGreaterThan(otherUpdates, 0)
        XCTAssertEqual(otherController.state.groups.map(\.id), [group])
        XCTAssertEqual(otherController.otherWindowHolding(group), manager.windowUUID)
        XCTAssertFalse(otherController.canMoveTabs(to: group))
        XCTAssertNil(otherController.state.selectedGroupID)
        XCTAssertNil(controller.otherWindowHolding(group))
        XCTAssertTrue(controller.canMoveTabs(to: group))
    }

    @MainActor
    func testSwitchingDestinationsPreservesGroupMembershipAndTabs() async throws {
        let (manager, controller) = try await fixture()
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        let id = try XCTUnwrap(controller.createGroup(name: "Saved", tabIDs: [ids[0]], normalTabIDs: ids))
        controller.selectGroup(id: nil)
        controller.reconcile(normalTabIDs: manager.normalTabs.map(\.tabUUID))
        XCTAssertEqual(manager.memberIDs(of: id), [ids[0]])
        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), ids)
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
        controller.deleteGroup(id: deleted)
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
        let restored = TabGroupManager()
        restored.load(groups.groups.map(\.data))
        XCTAssertEqual(restored.groups.map(\.title), ["First", "Work"])
        XCTAssertEqual(restored.groups.last?.icon, .sfSymbol("bag.fill"))
        XCTAssertEqual(restored.groups.last?.color, color)
    }

    @MainActor
    func testInvalidNameAndPrivateMembershipAreRejected() async throws {
        let (manager, controller) = try await fixture()
        let tabs = manager.normalTabs
        XCTAssertNil(controller.createGroup(name: "  ", normalTabIDs: []))
        let privateTab = manager.addTab(nil, isPrivate: true)
        let id = try XCTUnwrap(controller.createGroup(name: "Work",
                                                      tabIDs: [privateTab.tabUUID],
                                                      normalTabIDs: tabs.map(\.tabUUID)))
        XCTAssertTrue(manager.memberIDs(of: id).isEmpty)
        XCTAssertNil(privateTab.groupID)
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
    func testTabsWhoseGroupIsMissingFromTheCatalog_showInAllTabs() async throws {
        let (manager, controller) = try await fixture()
        let tabs = manager.normalTabs
        let ids = tabs.map(\.tabUUID)
        tabs[0].groupID = UUID()

        XCTAssertNil(controller.groupID(for: ids[0]))
        XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: ids), ids)
    }

    @MainActor
    func testInitialization_followsAlreadySelectedNormalGroup() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        let tab = manager.addTab(zombie: true, groupID: groupID)
        manager.selectTab(tab)

        let controller = try createController(for: manager)

        XCTAssertEqual(controller.state.selectedGroupID, groupID)
        XCTAssertEqual(controller.preferredTabID(normalTabIDs: [tab.tabUUID]), tab.tabUUID)
    }

    @MainActor
    func testInitialization_whilePrivate_followsTheMostRecentNormalGroupAfterAdmission() async throws {
        let groups = TabGroupManager()
        let manager = createSubject(groupManager: groups)
        let normal = manager.addTab(zombie: true)
        let older = manager.addTab(zombie: true)
        normal.lastExecutedTime = 20
        older.lastExecutedTime = 10
        let privateTab = manager.addTab(zombie: true, isPrivate: true)
        manager.selectTab(privateTab)
        let group = TabGroup(title: "Last normal group")
        normal.groupID = group.id
        let controller = try createController(for: manager)

        manager.tabGroupManager?.load([group].map(\.data))

        XCTAssertEqual(controller.state.selectedGroupID, group.id)
        XCTAssertTrue(manager.selectedTab === privateTab)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testBrowserSelection_followsNormalGroupsAndPreservesContextDuringPrivateBrowsing() async throws {
        mockProfile.prefs.setBool(false, forKey: PrefsKeys.Settings.closePrivateTabs)
        let groups = TabGroupManager()
        groups.load([])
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
        groups.assign([second], to: firstGroup)
        XCTAssertEqual(controller.state.selectedGroupID, firstGroup)
        groups.assign([second], to: nil)
        XCTAssertNil(controller.state.selectedGroupID)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testExplicitDestination_survivesMetadataChangesUntilItsTabIsSelected() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let currentGroup = try groups.createGroup(title: "Current")
        let destination = try groups.createGroup(title: "Empty")
        let selected = manager.addTab(zombie: true, groupID: currentGroup)
        manager.selectTab(selected)
        let controller = try createController(for: manager)
        controller.selectGroup(id: destination)

        try groups.updateGroup(currentGroup,
                               title: "Renamed",
                               color: TabGroup.defaultColor,
                               icon: TabGroup.defaultIcon)

        XCTAssertEqual(controller.state.selectedGroupID, destination)
        XCTAssertTrue(manager.selectedTab === selected)
        TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(destination)
        XCTAssertEqual(controller.state.selectedGroupID, destination)
        XCTAssertEqual(manager.selectedTab?.groupID, destination)
        XCTAssertEqual(manager.normalTabs.count, 2)
        controller.selectGroup(id: nil)
        TabGroupsTabActions(controller: controller, tabManager: manager).openGroup(destination)
        let selectedDestinationTab = try XCTUnwrap(manager.selectedTab)
        groups.assign([selectedDestinationTab], to: currentGroup)
        XCTAssertEqual(controller.state.selectedGroupID, currentGroup)
    }

    @MainActor
    func testColdRestore_updatesControllerCreatedBeforeTheSelectedGroupedTab() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let group = TabGroup(title: "Stored")
            let data = getMockTabData(count: 1) + getMockTabData(count: 1, groupID: group.id)
            let groups = TabGroupManager()
            let manager = createSubject(windowUUID: UUID(), groupManager: groups)
            let controller = try createController(for: manager)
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
            XCTAssertEqual(controller.state.selectedGroupID, group.id)
            XCTAssertEqual(controller.visibleTabIDs(normalTabIDs: manager.normalTabs.map(\.tabUUID)),
                           [data[1].id.uuidString])
            for tab in manager.tabs { await tab.close() }
        }
    }

    @MainActor
    func testGroupsLoad_showsTheSelectedTabsGroup() async throws {
        let group = TabGroup(title: "Recovered")
        let groups = TabGroupManager()
        let manager = createSubject(groupManager: groups)
        let tab = manager.addTab(zombie: true, groupID: group.id)
        manager.selectTab(tab)
        let controller = try createController(for: manager)
        XCTAssertNil(controller.state.selectedGroupID)
        var notifiedSelection: TabGroupID?
        controller.onChange = { notifiedSelection = $0.selectedGroupID }

        manager.tabGroupManager?.load([group].map(\.data))

        XCTAssertEqual(tab.groupID, group.id)
        XCTAssertEqual(controller.state.selectedGroupID, group.id)
        XCTAssertEqual(notifiedSelection, group.id)
        XCTAssertTrue(manager.selectedTab === tab)
    }

    @MainActor
    func testSelectionObservation_withFlagDisabled_doesNotChangeGroupContext() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let group = try groups.createGroup(title: "Work")
        let tab = manager.addTab(zombie: true, groupID: group)
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        let controller = try createController(for: manager)
        manager.selectTab(tab)

        XCTAssertNil(controller.state.selectedGroupID)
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

extension TabGroupManager {
    /// Moves live tabs between groups and notifies observers, as the controller does.
    func assign(_ tabs: [Tab], to groupID: TabGroupID?) {
        tabs.forEach { $0.groupID = groupID }
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }
}

extension TabManager {
    func memberIDs(of groupID: TabGroupID) -> [TabUUID] {
        normalTabs.filter { $0.groupID == groupID }.map(\.tabUUID)
    }
}
