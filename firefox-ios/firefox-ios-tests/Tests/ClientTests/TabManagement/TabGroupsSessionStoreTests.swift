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
    func testWindowsShareGroupsButKeepIndependentSelection() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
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
        XCTAssertEqual(first.state.groups, second.state.groups)
        XCTAssertEqual(first.state.selectedGroupID, id)
        XCTAssertNil(second.state.selectedGroupID)
    }

    @MainActor
    func testRemovingWindowOnlyDiscardsSelection() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let manager = createSubject(groupManager: groups)
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }
        let previous = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        let id = try XCTUnwrap(previous.createGroup(name: "Work", normalTabIDs: []))
        manager.prepareForWindowClose()
        TabGroupsSessionStore.removeController(for: manager.windowUUID)
        let replacement = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        XCTAssertFalse(previous === replacement)
        XCTAssertEqual(replacement.state.groups.map(\.id), [id])
        XCTAssertNil(replacement.state.selectedGroupID)
    }

    @MainActor
    func testTabsForSelectedTab_withFreshController_usesSelectedTabsGroup() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let tabs = generateTabs(count: 4)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTabs([tabs[0], tabs[2]], to: groupID)
        manager.selectTab(tabs[2])
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }
        let controller = try XCTUnwrap(
            TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        XCTAssertNil(controller.state.selectedGroupID)

        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), [tabs[0], tabs[2]])
        XCTAssertEqual(TabGroupsSessionStore.visibleNormalTabs(manager.normalTabs, for: manager.windowUUID),
                       [tabs[1], tabs[3]])

        manager.selectTab(tabs[1])

        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), [tabs[1], tabs[3]])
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
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTab(tabs[0], to: groupID)
        manager.selectTab(tabs[0])

        XCTAssertEqual(TabGroupsSessionStore.tabsForSelectedTab(in: manager), tabs)
    }

    @MainActor
    func testController_withFlagDisabled_doesNotCreateAControllerOrFilterNormalTabs() {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let groups = MockTabGroupManager()
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs, groupManager: groups)
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }

        XCTAssertNil(TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        XCTAssertEqual(TabGroupsSessionStore.visibleNormalTabs(tabs, for: manager.windowUUID), tabs)
        XCTAssertEqual(groups.restoreCalled, 0)
    }

    @MainActor
    func testController_withoutGroupManager_keepsNormalTabsVisible() {
        let tabs = generateTabs(count: 2)
        let manager = createSubject(tabs: tabs, isTabGroupsEnabled: false)
        defer { TabGroupsSessionStore.removeController(for: manager.windowUUID) }

        XCTAssertNil(TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        XCTAssertEqual(TabGroupsSessionStore.visibleNormalTabs(tabs, for: manager.windowUUID), tabs)
    }
}
