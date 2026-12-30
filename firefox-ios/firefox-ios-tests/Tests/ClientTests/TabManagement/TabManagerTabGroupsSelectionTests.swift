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

final class TabManagerTabGroupsSelectionTests: TabManagerTestsBase {
    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @MainActor
    private func createGroupedSubject(tabs: [Tab], groups: [TabGroup] = []) -> TabManagerImplementation {
        let groupManager = TabGroupManager()
        groupManager.load(groups.map(\.data))
        return createSubject(tabs: tabs, groupManager: groupManager)
    }

    @MainActor
    private func createGroup(in manager: TabManagerImplementation, with tabs: [Tab]) throws -> TabGroupID {
        let groupID = try XCTUnwrap(manager.tabGroupManager).createGroup(title: "Work")
        tabs.forEach { $0.groupID = groupID }
        return groupID
    }

    // MARK: - Closing tabs

    @MainActor
    func testClosingSelectedUngroupedTabSelectsRightNeighbor() throws {
        let tabs = generateTabs(count: 3)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[1])
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)
        XCTAssertNil(tabs[2].webView)

        manager.removeTab(tabs[1].tabUUID)

        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[0].tabUUID, tabs[2].tabUUID])
        XCTAssertTrue(manager.selectedTab === tabs[2])
        XCTAssertNotNil(tabs[2].webView)
        XCTAssertEqual(observer.selections.count, 1)
        let selection = try XCTUnwrap(observer.selections.first)
        XCTAssertTrue(selection.selected === tabs[2])
        XCTAssertTrue(selection.previous === tabs[1])
    }

    @MainActor
    func testClosingSelectedAdjacentGroupTabLoadsAndNotifiesReplacement() throws {
        let tabs = generateTabs(count: 4)
        let manager = createGroupedSubject(tabs: tabs)
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [tabs[1].tabUUID, tabs[2].tabUUID]))
        manager.selectTab(tabs[1])
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)
        XCTAssertNil(tabs[2].webView)

        manager.removeTab(tabs[1].tabUUID)

        XCTAssertTrue(manager.selectedTab === tabs[2])
        XCTAssertEqual(manager.selectedTab?.groupID, groupID)
        XCTAssertNotNil(tabs[2].webView)
        XCTAssertEqual(observer.selections.count, 1)
        let selection = try XCTUnwrap(observer.selections.first)
        XCTAssertTrue(selection.selected === tabs[2])
        XCTAssertTrue(selection.previous === tabs[1])
    }

    @MainActor
    func testClosingSelectedLastTabReportsRemovedTabAsPreviousSelection() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[1])
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        manager.removeTab(tabs[1].tabUUID)

        XCTAssertEqual(observer.selections.count, 1)
        let selection = try XCTUnwrap(observer.selections.first)
        XCTAssertTrue(selection.selected === tabs[0])
        XCTAssertTrue(selection.previous === tabs[1])
    }

    @MainActor
    func testClosingInterleavedGroupTabReportsRemovedTabInsteadOfUngroupedTab() throws {
        let tabs = generateTabs(count: 4)
        let manager = createGroupedSubject(tabs: tabs)
        _ = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [tabs[0].tabUUID, tabs[2].tabUUID]))
        manager.selectTab(tabs[2])
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        manager.removeTab(tabs[2].tabUUID)

        XCTAssertEqual(observer.selections.count, 1)
        let selection = try XCTUnwrap(observer.selections.first)
        XCTAssertTrue(selection.selected === tabs[0])
        XCTAssertTrue(selection.previous === tabs[2])
    }

    @MainActor
    func testClosingGroupTabSelectsRightThenLeftNeighborWithinGroup() throws {
        let tabs = generateTabs(count: 5)
        let manager = createGroupedSubject(tabs: tabs)
        let ids = tabs.map(\.tabUUID)
        let group = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [ids[0], ids[2], ids[4]]))
        tabs[2].parent = tabs[1]
        manager.selectTab(tabs[2])

        manager.removeTab(ids[2])
        XCTAssertEqual(manager.selectedTab?.tabUUID, ids[4])

        manager.removeTab(ids[4])
        XCTAssertEqual(manager.selectedTab?.tabUUID, ids[0])
        XCTAssertEqual(manager.selectedTabGroupID, group)
    }

    @MainActor
    func testClosingSelectedTabPrefersSurvivingVisibleParentWhenMostRecent() {
        let tabs = generateTabs(count: 4)
        let manager = createGroupedSubject(tabs: tabs)
        tabs[2].parent = tabs[0]
        manager.selectTab(tabs[0])
        manager.selectTab(tabs[2])

        manager.removeTab(tabs[2].tabUUID)

        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[0].tabUUID)
    }

    @MainActor
    func testClosingNormalTabsPreservesPrivateSelectionWithoutSelectingNormalTab() throws {
        let normalTabs = generateTabs(count: 2)
        let privateTab = try XCTUnwrap(generateTabs(ofType: .privateAny, count: 1).first)
        let manager = createGroupedSubject(tabs: normalTabs + [privateTab])
        manager.selectTab(privateTab)
        mockThemeManager.setPrivateThemeCalls.removeAll()
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        manager.removeTabs(normalTabs)

        XCTAssertEqual(manager.selectedTab?.tabUUID, privateTab.tabUUID)
        XCTAssertEqual(manager.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        XCTAssertTrue(manager.normalTabs.isEmpty)
        XCTAssertEqual(mockThemeManager.setPrivateThemeCalls, [true])
        XCTAssertTrue(try XCTUnwrap(observer.selections.first).previous === privateTab)
    }

    @MainActor
    func testClosingBackgroundTabPreservesSelectedNormalTabAfterIndexChanges() {
        let tabs = generateTabs(count: 3)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[2])

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[2].tabUUID)
    }

    @MainActor
    func testClosingBackgroundTab_withUnchangedSelection_doesNotReselectOrUpdateLastUsedTime() {
        let tabs = generateTabs(count: 3)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[0])
        tabs[0].lastExecutedTime = testDate.toTimestamp()
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        manager.removeTab(tabs[2].tabUUID)

        XCTAssertTrue(manager.selectedTab === tabs[0])
        XCTAssertEqual(tabs[0].lastExecutedTime, testDate.toTimestamp())
        XCTAssertTrue(observer.selections.isEmpty)
    }

    @MainActor
    func testClosingBackgroundTab_preservesGroupedSelectionWithoutAddingTab() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        let groupID = try createGroup(in: manager, with: [tabs[1]])
        manager.selectTab(tabs[1])
        XCTAssertEqual(manager.selectedTabGroupID, groupID)

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[1].tabUUID)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[1].tabUUID])
        XCTAssertEqual(manager.selectedTab?.groupID, groupID)
    }

    @MainActor
    func testClosingBackgroundTab_preservesAnExplicitDestinationDuringIndexRepair() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        _ = try createGroup(in: manager, with: [tabs[1]])
        let destination = try XCTUnwrap(manager.tabGroupManager).createGroup(title: "Tray")
        manager.selectTab(tabs[1])
        manager.selectTabGroup(destination, selectingTab: false)

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertTrue(manager.selectedTab === tabs[1])
        XCTAssertEqual(manager.selectedTabGroupID, destination)
        XCTAssertEqual(manager.normalTabs.count, 1)
    }

    @MainActor
    func testClosingSelectedTab_selectsNeighborInItsGroup() throws {
        let tabs = generateTabs(count: 3)
        let manager = createGroupedSubject(tabs: tabs)
        let groupID = try createGroup(in: manager, with: [tabs[0], tabs[1]])
        manager.selectTab(tabs[0])
        XCTAssertEqual(manager.selectedTabGroupID, groupID)

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertTrue(manager.selectedTab === tabs[1])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[1].tabUUID, tabs[2].tabUUID])
        XCTAssertEqual(manager.selectedTabGroupID, groupID)
    }

    @MainActor
    func testClosingSelectedTab_withDifferentDestination_selectsNeighborInItsGroup() throws {
        let tabs = generateTabs(count: 3)
        let manager = createGroupedSubject(tabs: tabs)
        let selectedGroup = try createGroup(in: manager, with: [tabs[0], tabs[1]])
        let otherGroup = try createGroup(in: manager, with: [tabs[2]])
        manager.selectTab(tabs[0])
        manager.selectTabGroup(otherGroup, selectingTab: false)

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertTrue(manager.selectedTab === tabs[1])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[1].tabUUID, tabs[2].tabUUID])
        XCTAssertEqual(manager.selectedTabGroupID, selectedGroup)
    }

    @MainActor
    func testClosingBackgroundTab_withoutSelection_doesNotSelectOrAddTab() {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)
        XCTAssertNil(manager.selectedTab)

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertNil(manager.selectedTab)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tabs[1].tabUUID])
        XCTAssertTrue(observer.selections.isEmpty)
        XCTAssertNil(tabs[1].webView)
    }

    @MainActor
    func testClosingActiveGroupTabSelectsAnotherTabInThatGroup() throws {
        let tabs = generateTabs(count: 3)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[0])
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [tabs[0].tabUUID, tabs[1].tabUUID]))

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertEqual(manager.selectedTabGroupID, groupID)
        XCTAssertEqual(manager.visibleTabIDs, [tabs[1].tabUUID])
        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[1].tabUUID)
    }

    @MainActor
    func testClosingAllTabsInGroupOpensBlankTabInGroup() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[0])
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [tabs[0].tabUUID]))
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertEqual(manager.selectedTabGroupID, groupID)
        XCTAssertEqual(manager.visibleTabIDs.count, 1)
        XCTAssertEqual(manager.selectedTab?.tabUUID, manager.visibleTabIDs.first)
        XCTAssertTrue(try XCTUnwrap(observer.selections.first).previous === tabs[0])
    }

    @MainActor
    func testClosingAllUngroupedTabsOpensBlankUngroupedTab() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[0])
        manager.createTabGroup(name: "Work", tabIDs: [tabs[1].tabUUID])
        manager.selectTabGroup(nil, selectingTab: false)

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertNil(manager.selectedTabGroupID)
        XCTAssertEqual(manager.visibleTabIDs.count, 1)
        XCTAssertEqual(manager.selectedTab?.tabUUID, manager.visibleTabIDs.first)
    }

    @MainActor
    func testClosingAllNormalTabsCreatesOneBlankTab() {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[0])

        manager.removeTabs(tabs)

        XCTAssertEqual(manager.normalTabs.count, 1)
        XCTAssertEqual(manager.selectedTab?.tabUUID, manager.normalTabs.first?.tabUUID)
        XCTAssertEqual(manager.visibleTabIDs.count, 1)
    }

    @MainActor
    func testClosingGroupedTab_keepsNeighborLastUsedTimeWhenParentIsNotMostRecent() throws {
        let tabs = generateTabs(count: 4)
        let manager = createGroupedSubject(tabs: tabs)
        _ = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: tabs.map(\.tabUUID)))
        tabs[2].parent = tabs[0]
        manager.selectTab(tabs[2])
        tabs[0].lastExecutedTime = testDate.toTimestamp()
        tabs[1].lastExecutedTime = testDate.addingTimeInterval(60).toTimestamp()
        tabs[3].lastExecutedTime = testDate.addingTimeInterval(30).toTimestamp()
        let neighborLastUsed = tabs[3].lastExecutedTime

        manager.removeTab(tabs[2].tabUUID)

        XCTAssertTrue(manager.selectedTab === tabs[3])
        XCTAssertEqual(tabs[3].lastExecutedTime, neighborLastUsed)
    }

    @MainActor
    func testClosingTabs_withFlagDisabled_usesTheUngroupedRemoval() throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let tabs = generateTabs(count: 4)
        let manager = createGroupedSubject(tabs: tabs)
        tabs[0].groupID = UUID()
        tabs[2].groupID = tabs[0].groupID
        manager.selectTab(tabs[0])

        manager.removeTab(tabs[0].tabUUID)

        XCTAssertTrue(manager.selectedTab === tabs[1])
    }

    // MARK: - Showing a group

    @MainActor
    func testOpeningCurrentGroup_doesNotReselectTabOrChangeLastUsedTime() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: tabs.map(\.tabUUID)))
        manager.selectTab(tabs[1])
        tabs[1].lastExecutedTime = testDate.toTimestamp()
        manager.selectTabGroup(nil, selectingTab: false)
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        manager.selectTabGroup(groupID, selectingTab: true)

        XCTAssertEqual(manager.selectedTabGroupID, groupID)
        XCTAssertTrue(manager.selectedTab === tabs[1])
        XCTAssertEqual(tabs[1].lastExecutedTime, testDate.toTimestamp())
        XCTAssertTrue(observer.selections.isEmpty)
    }

    @MainActor
    func testMovingSelectedTabShowsItsNewGroupAndKeepsItSelected() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[0])
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work"))
        manager.selectTabGroup(nil, selectingTab: false)

        manager.moveTabs([tabs[0].tabUUID], toGroup: groupID)

        XCTAssertEqual(manager.selectedTabGroupID, groupID)
        XCTAssertEqual(manager.visibleTabIDs, [tabs[0].tabUUID])
        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[0].tabUUID)
    }

    @MainActor
    func testMovingBackgroundTab_keepsTheShownGroup() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[0])
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work"))
        manager.selectTabGroup(nil, selectingTab: false)

        manager.moveTabs([tabs[1].tabUUID], toGroup: groupID)

        XCTAssertNil(manager.selectedTabGroupID)
        XCTAssertEqual(manager.memberIDs(of: groupID), [tabs[1].tabUUID])
        XCTAssertTrue(manager.selectedTab === tabs[0])
    }

    @MainActor
    func testOpeningGroupWithoutSelectingTabPreservesPrivateTabsAndSelection() throws {
        mockProfile.prefs.setBool(true, forKey: PrefsKeys.Settings.closePrivateTabs)
        let normalTabs = generateTabs(count: 2)
        let privateTab = try XCTUnwrap(generateTabs(ofType: .privateAny, count: 1).first)
        let manager = createGroupedSubject(tabs: normalTabs + [privateTab])
        let groupID = try createGroup(in: manager, with: [normalTabs[0]])
        manager.selectTab(privateTab)
        manager.selectTabGroup(nil, selectingTab: false)
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)

        manager.selectTabGroup(groupID, selectingTab: false)

        XCTAssertTrue(manager.selectedTab === privateTab)
        XCTAssertEqual(manager.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), normalTabs.map(\.tabUUID))
        XCTAssertEqual(manager.selectedTabGroupID, groupID)
        XCTAssertTrue(observer.selections.isEmpty)
    }

    @MainActor
    func testOpeningAnotherGroup_keepsTheCurrentTabInItsGroup() {
        let tabs = generateTabs(count: 1)
        let current = TabGroup(title: "Current")
        let destination = TabGroup(title: "Destination")
        tabs[0].groupID = current.id
        let manager = createGroupedSubject(tabs: tabs, groups: [current, destination])
        manager.selectTab(tabs[0])
        XCTAssertEqual(manager.selectedTabGroupID, current.id)

        manager.selectTabGroup(destination.id, selectingTab: true)

        XCTAssertEqual(tabs[0].groupID, current.id)
        XCTAssertEqual(manager.selectedTabGroupID, destination.id)
        XCTAssertEqual(manager.selectedTab?.groupID, destination.id)
        XCTAssertEqual(manager.normalTabs.count, 2)
    }

    @MainActor
    func testOpeningGroupSelectsItsExistingTabs() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        let id = try XCTUnwrap(manager.createTabGroup(name: "Saved", tabIDs: [tabs[0].tabUUID]))
        manager.selectTabGroup(nil, selectingTab: false)

        manager.selectTabGroup(id, selectingTab: true)

        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), tabs.map(\.tabUUID))
        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[0].tabUUID)
        XCTAssertEqual(manager.selectedTabGroupID, id)
        XCTAssertEqual(manager.memberIDs(of: id), [tabs[0].tabUUID])
    }

    @MainActor
    func testOpeningGroup_withRememberedSelection_doesNotSelectOrLoadFirstTab() throws {
        let tabs = generateTabs(count: 3)
        let manager = createGroupedSubject(tabs: tabs)
        let ids = tabs.map(\.tabUUID)
        let groupID = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [ids[0], ids[1]]))
        manager.selectTab(tabs[1])
        manager.selectTab(tabs[2])
        let firstTabLastUsed = tabs[0].lastExecutedTime
        let observer = TabSelectionObserver()
        manager.addDelegate(observer)
        XCTAssertNil(manager.selectedTabGroupID)
        XCTAssertNil(tabs[0].webView)

        manager.selectTabGroup(groupID, selectingTab: true)

        XCTAssertEqual(manager.selectedTab?.tabUUID, ids[1])
        XCTAssertNil(tabs[0].webView)
        XCTAssertEqual(tabs[0].lastExecutedTime, firstTabLastUsed)
        XCTAssertEqual(observer.selections.count, 1)
        XCTAssertTrue(try XCTUnwrap(observer.selections.first).selected === tabs[1])
        XCTAssertTrue(try XCTUnwrap(observer.selections.first).previous === tabs[2])
    }

    @MainActor
    func testOpeningRestoredEmptyGroupCreatesAndSelectsTabInGroup() {
        let group = TabGroup(title: "Saved")
        let tabs = generateTabs(count: 1)
        let manager = createGroupedSubject(tabs: tabs, groups: [group])
        manager.selectTab(tabs[0])

        manager.selectTabGroup(group.id, selectingTab: true)

        XCTAssertEqual(manager.selectedTabGroupID, group.id)
        XCTAssertEqual(manager.selectedTab?.groupID, group.id)
        XCTAssertEqual(manager.normalTabs.count, 2)
    }

    @MainActor
    func testOpeningUngroupedDestinationWithNoTabsCreatesAndSelectsUngroupedTab() throws {
        let tabs = generateTabs(count: 1)
        let manager = createGroupedSubject(tabs: tabs)
        let group = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: tabs.map(\.tabUUID)))
        manager.selectTab(tabs[0])

        manager.selectTabGroup(nil, selectingTab: true)

        XCTAssertNil(manager.selectedTabGroupID)
        XCTAssertNotNil(manager.selectedTab)
        XCTAssertNil(manager.selectedTab?.groupID)
        XCTAssertNotEqual(manager.selectedTab?.tabUUID, tabs[0].tabUUID)
        XCTAssertEqual(manager.memberIDs(of: group), [tabs[0].tabUUID])
    }

    @MainActor
    func testOpeningUngroupedDestinationRestoresRememberedSelection() throws {
        let tabs = generateTabs(count: 3)
        let manager = createGroupedSubject(tabs: tabs)
        manager.selectTab(tabs[2])
        _ = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [tabs[0].tabUUID]))
        manager.selectTab(tabs[0])

        manager.selectTabGroup(nil, selectingTab: true)

        XCTAssertEqual(manager.selectedTab?.tabUUID, tabs[2].tabUUID)
    }

    @MainActor
    func testOpeningGroup_withFlagDisabled_doesNothing() throws {
        let tabs = generateTabs(count: 2)
        let manager = createGroupedSubject(tabs: tabs)
        let groupID = try createGroup(in: manager, with: [tabs[1]])
        manager.selectTab(tabs[0])
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        manager.selectTabGroup(groupID, selectingTab: true)

        XCTAssertNil(manager.selectedTabGroupID)
        XCTAssertTrue(manager.selectedTab === tabs[0])
    }
}

final class TabManagerTabGroupsBrowserTests: TabManagerTestsBase {
    @MainActor private lazy var navigationDelegate = TabGroupsNavigationDelegate()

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
            StoreTestUtilityHelper.resetStore()
        }
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @MainActor
    func testCloseKeyCommandKeepsSelectionInGroupOnlyWhenEnabled() throws {
        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            let manager = try createGroupedManager()
            let tabs = manager.tabs
            let browser = createBrowser(tabManager: manager)
            let observer = TabSelectionObserver()
            manager.addDelegate(observer)

            browser.closeTabKeyCommand()

            XCTAssertTrue(manager.selectedTab === tabs[enabled ? 2 : 1])
            XCTAssertNotNil(manager.selectedTab?.webView)
            XCTAssertEqual(observer.selections.count, 1)
            XCTAssertTrue(try XCTUnwrap(observer.selections.first).previous === tabs[0])
        }
    }

    @MainActor
    func testTopTabCloseKeepsSelectionInGroupOnlyWhenEnabled() throws {
        let savedOrder = TabDisplayOrder.defaults.object(forKey: PrefsKeys.KeyTabDisplayOrder)
        defer { TabDisplayOrder.defaults.set(savedOrder, forKey: PrefsKeys.KeyTabDisplayOrder) }
        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            let manager = try createGroupedManager()
            let tabs = manager.tabs
            let displayer = TabGroupsTopTabDisplayer()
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
        }
    }

    @MainActor
    func testKeyboardTabSelectionUsesCurrentGroupOnlyWhenEnabled() throws {
        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            let manager = try createGroupedManager()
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
        }
    }

    @MainActor
    func testKeyboardTabSelectionAndCloseKeepPrivateBehavior() throws {
        let privateTabs = generateTabs(ofType: .privateAny, count: 2)
        let normalTab = try XCTUnwrap(generateTabs(count: 1).first)
        let groups = TabGroupManager()
        groups.load([])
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
    func testUndoCloseKeyCommandInheritsCurrentGroupOnlyWhenEnabled() throws {
        for enabled in [true, false] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: enabled) }
            let manager = try createGroupedManager()
            let tabs = manager.tabs
            let browser = createBrowser(tabManager: manager)
            let url = URL(string: "https://example.com/closed-tab")!
            mockProfile.recentlyClosedTabs.addTab(url, title: "Closed", lastExecutedTime: nil)

            browser.undoLastTabClosedKeyCommand()

            let restored = try XCTUnwrap(manager.selectedTab)
            XCTAssertEqual(restored.url, url)
            XCTAssertEqual(restored.groupID, enabled ? tabs[0].groupID : nil)
            XCTAssertNotEqual(restored.tabUUID, tabs[0].tabUUID)
        }
    }

    @MainActor
    func testJavaScriptCloseKeepsSelectionInGroup() async throws {
        let manager = try createGroupedManager()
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
    }

    @MainActor
    private func createGroupedManager(file: StaticString = #filePath,
                                      line: UInt = #line) throws -> TabManagerImplementation {
        let tabs = generateTabs(count: 4)
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(tabs: tabs, groupManager: groups, file: file, line: line)
        let groupID = try groups.createGroup(title: "Work")
        tabs[0].groupID = groupID
        tabs[2].groupID = groupID
        manager.selectTab(tabs[0])
        return manager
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
private final class TabGroupsNavigationDelegate: NSObject, WKNavigationDelegate {}

@MainActor
private final class TabGroupsTopTabDisplayer: TabDisplayerDelegate {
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
