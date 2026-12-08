// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import XCTest

@testable import Client

final class TabPanelStateTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        await DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    // MARK: - TabPanelMiddlewareActionType
    @MainActor
    func testTabsState_didLoadTabPanel() {
        let initialState = createInitialState()
        XCTAssertTrue(initialState.tabs.isEmpty)
        let reducer = tabsPanelReducer()
        let tabs = createTabs()
        let privateTabs = createTabs(isPrivate: true)
        let tabDisplayModel = TabDisplayModel(isPrivateMode: true,
                                              tabs: tabs,
                                              normalTabsCount: "\(tabs.count)",
                                              privateTabsCount: "\(privateTabs.count)",
                                              enableDeleteTabsButton: true)
        let action = TabPanelMiddlewareAction(tabDisplayModel: tabDisplayModel,
                                              windowUUID: .XCTestDefaultUUID,
                                              actionType: TabPanelMiddlewareActionType.didLoadTabPanel)
        let newState = reducer.legacyReducer(initialState, action)
        XCTAssertEqual(newState.tabs, tabs)
        XCTAssertTrue(newState.isPrivateMode)
    }

    @MainActor
    func testTabsState_didChangeTabPanel() {
        let initialState = createInitialState()
        XCTAssertTrue(initialState.tabs.isEmpty)
        let reducer = tabsPanelReducer()
        let tabs = createTabs()
        let privateTabs = createTabs(isPrivate: true)
        let tabDisplayModel = TabDisplayModel(isPrivateMode: true,
                                              tabs: tabs,
                                              normalTabsCount: "\(tabs.count)",
                                              privateTabsCount: "\(privateTabs.count)",
                                              enableDeleteTabsButton: true)
        let action = TabPanelMiddlewareAction(tabDisplayModel: tabDisplayModel,
                                              windowUUID: .XCTestDefaultUUID,
                                              actionType: TabPanelMiddlewareActionType.didChangeTabPanel)
        let newState = reducer.legacyReducer(initialState, action)
        XCTAssertEqual(newState.tabs, tabs)
        XCTAssertTrue(newState.isPrivateMode)
    }

    @MainActor
    func testTabsState_tabPanelUpdates_keepTheWindowsTabGroups() {
        let reducer = tabsPanelReducer()
        let group = TabGroup(title: "Work")
        var groupedTab = TabModel.emptyState(tabUUID: createTabUUID(), title: "Grouped")
        groupedTab.groupID = group.id
        var tabDisplayModel = TabDisplayModel(isPrivateMode: false,
                                              tabs: [groupedTab],
                                              normalTabsCount: "1",
                                              privateTabsCount: "0",
                                              enableDeleteTabsButton: true)
        tabDisplayModel.tabGroups = [group]
        tabDisplayModel.selectedTabGroupID = group.id
        tabDisplayModel.otherWindowTabGroupIDs = [group.id]
        let actionTypes: [TabPanelMiddlewareActionType] = [.didLoadTabPanel, .didChangeTabPanel, .refreshTabs]

        for actionType in actionTypes {
            let action = TabPanelMiddlewareAction(tabDisplayModel: tabDisplayModel,
                                                  windowUUID: .XCTestDefaultUUID,
                                                  actionType: actionType)
            let newState = reducer.legacyReducer(createInitialState(), action)

            XCTAssertEqual(newState.tabGroups, [group])
            XCTAssertEqual(newState.selectedTabGroupID, group.id)
            XCTAssertEqual(newState.tabs.map(\.groupID), [group.id])
            let keptState = TabsPanelState.defaultState(from: newState)
            XCTAssertEqual(keptState.tabGroups, [group])
            XCTAssertEqual(keptState.selectedTabGroupID, group.id)
            XCTAssertEqual(keptState.otherWindowTabGroupIDs, [group.id])
        }
    }

    func testTabsState_canMoveTabsOnlyToGroupsThisWindowHolds() {
        let local = TabGroupID()
        let foreign = TabGroupID()
        let state = createInitialState().copy(otherWindowTabGroupIDs: [foreign])

        XCTAssertTrue(state.canMoveTabs(toGroup: nil))
        XCTAssertTrue(state.canMoveTabs(toGroup: local))
        XCTAssertFalse(state.canMoveTabs(toGroup: foreign))
    }

    @MainActor
    func testTabsState_willAppearTabPanel() throws {
        let tabs = createOneSelectedTab()
        let expectedIndex = tabs.firstIndex(where: \.isSelected)
        let initialState = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: false)
            .copy(tabs: tabs)
        let reducer = tabsPanelReducer()
        let action = TabPanelMiddlewareAction(
            windowUUID: .XCTestDefaultUUID,
            actionType: TabPanelMiddlewareActionType.willAppearTabPanel
        )
        let newState = reducer.legacyReducer(initialState, action)

        let scrollState = try XCTUnwrap(newState.scrollState)
        XCTAssertEqual(expectedIndex, scrollState.toIndex)
    }

    @MainActor
    func testTabsState_refreshTabs() throws {
        let initialState = createInitialState()
        let reducer = tabsPanelReducer()
        let tabs = createOneSelectedTab()
        let privateTabs = createTabs(isPrivate: true)
        let tabDisplayModel = TabDisplayModel(isPrivateMode: false,
                                              tabs: tabs,
                                              normalTabsCount: "\(tabs.count)",
                                              privateTabsCount: "\(privateTabs.count)",
                                              enableDeleteTabsButton: true)
        let action = TabPanelMiddlewareAction(
            tabDisplayModel: tabDisplayModel,
            windowUUID: .XCTestDefaultUUID,
            actionType: TabPanelMiddlewareActionType.refreshTabs
        )
        let newState = reducer.legacyReducer(initialState, action)

        XCTAssertEqual(newState.tabs, tabs)
    }

    // MARK: - createTabScrollBehavior

    func testCreateTabScrollBehavior_forScrollToSelectedTab_noTabs() {
        let scrollBehavior: TabScrollBehavior = .scrollToSelectedTab(shouldAnimate: false)

        let initialState = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: false)

        let scrollState = TabsPanelState.createTabScrollBehavior(forState: initialState, withScrollBehavior: scrollBehavior)

        XCTAssertNil(scrollState)
    }

    func testCreateTabScrollBehavior_forScrollToSelectedTab_forTabs() {
        let tabCount = 3
        var tabModels = createTabs(count: tabCount)
        let selectedTab = TabModel.emptyState(tabUUID: createTabUUID(), title: "Selected Tab", isSelected: true)
        tabModels.append(selectedTab) // At index tabCount

        let scrollBehavior: TabScrollBehavior = .scrollToSelectedTab(shouldAnimate: false)

        let initialState = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: false)
            .copy(tabs: tabModels)

        let scrollState = TabsPanelState.createTabScrollBehavior(forState: initialState, withScrollBehavior: scrollBehavior)

        XCTAssertNotNil(scrollState)
        XCTAssertEqual(scrollState?.toIndex, tabCount)
    }

    func testCreateTabScrollBehavior_forScrollToSelectedTab_noSelectedTab_returnsLastTab_ifTabsNotEmpty() {
        let tabCount = 3
        let tabModels: [TabModel] = createTabs(count: tabCount)
        let scrollBehavior: TabScrollBehavior = .scrollToSelectedTab(shouldAnimate: false)

        let initialState = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: false)
            .copy(tabs: tabModels)

        let scrollState = TabsPanelState.createTabScrollBehavior(forState: initialState, withScrollBehavior: scrollBehavior)

        XCTAssertNotNil(scrollState)
        XCTAssertEqual(scrollState?.toIndex, tabCount - 1, "Should return the last tab if there is no selected tab")
    }

    func testCreateTabScrollBehavior_forScrollToSelectedTab_noSelectedTab_returnsNil_ifTabsEmpty() {
        let scrollBehavior: TabScrollBehavior = .scrollToSelectedTab(shouldAnimate: false)

        let initialState = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: false)

        let scrollState = TabsPanelState.createTabScrollBehavior(forState: initialState, withScrollBehavior: scrollBehavior)

        XCTAssertNil(scrollState)
    }

    func testCreateTabScrollBehavior_forScrollToTab_noTabs() {
        let scrollBehavior: TabScrollBehavior = .scrollToTab(withTabUUID: createTabUUID(), shouldAnimate: false)

        let initialState = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: false)

        let scrollState = TabsPanelState.createTabScrollBehavior(forState: initialState, withScrollBehavior: scrollBehavior)

        XCTAssertNil(scrollState)
    }

    func testCreateTabScrollBehavior_forScrollToTab_aNormalOrPrivateTab_forTabs() {
        let testTabUUID = createTabUUID()
        let tabCount = 3
        var tabModels = createTabs(count: tabCount)
        let selectedTab = TabModel.emptyState(tabUUID: testTabUUID, title: "Selected Tab", isSelected: true)
        tabModels.append(selectedTab) // At index tabCount

        let scrollBehavior: TabScrollBehavior = .scrollToTab(withTabUUID: testTabUUID, shouldAnimate: false)

        let initialState = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: false)
            .copy(tabs: tabModels)

        let scrollState = TabsPanelState.createTabScrollBehavior(forState: initialState, withScrollBehavior: scrollBehavior)

        XCTAssertNotNil(scrollState)
        XCTAssertEqual(scrollState?.toIndex, tabCount)
    }

    func testCreateTabScrollBehavior_forScrollToTab_tabDoesntExist() {
        let tabModels = createTabs()
        let scrollBehavior: TabScrollBehavior = .scrollToTab(withTabUUID: createTabUUID(), shouldAnimate: false)

        let initialState = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: false)
            .copy(tabs: tabModels)

        let scrollState = TabsPanelState.createTabScrollBehavior(forState: initialState, withScrollBehavior: scrollBehavior)

        XCTAssertNil(scrollState)
    }

    // MARK: - Private
    private func createTabUUID() -> TabUUID {
        return UUID().uuidString
    }

    private func tabsPanelReducer() -> Reducer<TabsPanelState> {
        return TabsPanelState.reducer
    }

    private func createInitialState() -> TabsPanelState {
        return TabsPanelState(windowUUID: .XCTestDefaultUUID)
    }

    private func createOneSelectedTab() -> [TabModel] {
        return [
            .emptyState(tabUUID: createTabUUID(), title: "Tab 0"),
            .emptyState(tabUUID: createTabUUID(), title: "Tab 1", isSelected: true),
            .emptyState(tabUUID: createTabUUID(), title: "Tab 2")
        ]
    }

    private func createTabs(count: Int = 3, isPrivate: Bool = false) -> [TabModel] {
        return (0 ..< count).map { index in
            .emptyState(tabUUID: createTabUUID(), title: "Tab\(index)", isPrivate: isPrivate)
        }
    }
}
