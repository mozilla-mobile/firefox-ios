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
        let tabDisplayModel = TabDisplayModel(isPrivateMode: false,
                                              tabs: [groupedTab],
                                              normalTabsCount: "1",
                                              privateTabsCount: "0",
                                              enableDeleteTabsButton: true,
                                              tabGroups: [group],
                                              selectedTabGroupID: group.id)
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
        }
    }

    @MainActor
    func testTabSelection_togglesShownTabsOnlyWhileSelecting() {
        let tabs = createTabs()
        let initialState = createInitialState().copy(tabs: tabs)

        XCTAssertTrue(reduce(initialState, .toggleTab(tabs[0].tabUUID)).selectedTabIDs.isEmpty)
        XCTAssertTrue(reduce(initialState, .toggleAllTabs).selectedTabIDs.isEmpty)

        var state = reduce(initialState, .startSelection)
        state = reduce(state, .toggleTab("missing-tab"))
        state = reduce(state, .toggleTab(tabs[1].tabUUID))

        XCTAssertTrue(state.isSelectingTabs)
        XCTAssertEqual(state.selectedTabIDs, [tabs[1].tabUUID])

        state = reduce(state, .toggleTab(tabs[1].tabUUID))

        XCTAssertTrue(state.selectedTabIDs.isEmpty)
    }

    @MainActor
    func testTabSelection_toggleAllTabs_selectsShownTabsOrClearsAnySelection() {
        let tabs = createTabs()
        var state = reduce(createInitialState().copy(tabs: tabs), .startSelection)

        state = reduce(state, .toggleAllTabs)
        XCTAssertEqual(state.selectedTabIDs, Set(tabs.map(\.tabUUID)))

        state = reduce(state, .toggleAllTabs)
        XCTAssertTrue(state.selectedTabIDs.isEmpty)

        state = reduce(state, .toggleTab(tabs[1].tabUUID))
        state = reduce(state, .toggleAllTabs)
        XCTAssertTrue(state.selectedTabIDs.isEmpty)
    }

    @MainActor
    func testTabSelection_withSelectedGroup_selectsOnlyTheGroupsTabs() {
        let group = TabGroup(title: "Work")
        var tabs = createTabs()
        tabs[1].groupID = group.id
        let groupState = createInitialState()
            .copy(tabs: tabs)
            .copy(tabGroups: [group])
            .copy(selectedTabGroupID: group.id)
        var state = reduce(groupState, .startSelection)

        state = reduce(state, .toggleTab(tabs[0].tabUUID))
        state = reduce(state, .toggleAllTabs)

        XCTAssertEqual(state.selectedTabIDs, [tabs[1].tabUUID])
    }

    @MainActor
    func testTabSelection_endSelection_clearsTheSelection() {
        let tabs = createTabs()
        var state = reduce(createInitialState().copy(tabs: tabs), .startSelection)
        state = reduce(state, .toggleAllTabs)

        state = reduce(state, .endSelection)

        XCTAssertFalse(state.isSelectingTabs)
        XCTAssertTrue(state.selectedTabIDs.isEmpty)
    }

    @MainActor
    func testTabSelection_refreshTabs_keepsSelectingAndDropsClosedTabs() {
        let tabs = createTabs()
        var state = reduce(createInitialState().copy(tabs: tabs), .startSelection)
        state = reduce(state, .toggleAllTabs)
        let tabDisplayModel = TabDisplayModel(isPrivateMode: false,
                                              tabs: [tabs[0], tabs[2]],
                                              normalTabsCount: "2",
                                              privateTabsCount: "0",
                                              enableDeleteTabsButton: true)
        let action = TabPanelMiddlewareAction(tabDisplayModel: tabDisplayModel,
                                              windowUUID: .XCTestDefaultUUID,
                                              actionType: TabPanelMiddlewareActionType.refreshTabs)

        let newState = tabsPanelReducer().legacyReducer(state, action)

        XCTAssertTrue(newState.isSelectingTabs)
        XCTAssertEqual(newState.selectedTabIDs, [tabs[0].tabUUID, tabs[2].tabUUID])
    }

    @MainActor
    func testTabSelection_loadingOrChangingThePanel_endsSelection() {
        let tabs = createTabs()
        var selectingState = reduce(createInitialState().copy(tabs: tabs), .startSelection)
        selectingState = reduce(selectingState, .toggleAllTabs)
        let tabDisplayModel = TabDisplayModel(isPrivateMode: false,
                                              tabs: tabs,
                                              normalTabsCount: "3",
                                              privateTabsCount: "0",
                                              enableDeleteTabsButton: true)
        let actionTypes: [TabPanelMiddlewareActionType] = [.didLoadTabPanel, .didChangeTabPanel]

        for actionType in actionTypes {
            let action = TabPanelMiddlewareAction(tabDisplayModel: tabDisplayModel,
                                                  windowUUID: .XCTestDefaultUUID,
                                                  actionType: actionType)
            let newState = tabsPanelReducer().legacyReducer(selectingState, action)

            XCTAssertFalse(newState.isSelectingTabs)
            XCTAssertTrue(newState.selectedTabIDs.isEmpty)
        }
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

    @MainActor
    private func reduce(_ state: TabsPanelState, _ action: TabSelectionAction) -> TabsPanelState {
        return tabsPanelReducer().modernReducer(state, action, .XCTestDefaultUUID)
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
