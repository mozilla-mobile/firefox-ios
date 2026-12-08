// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import WebKit
import Common
import TabDataStore
import XCTest

@testable import Client

class MockTabManager: TabManager {
    var tabGroupManager: (any TabGroupManaging)?
    var deletedTabGroupIDs: [TabGroupID] = []
    var ungroupedTabGroupIDs: [TabGroupID] = []
    var selectedTabGroupID: TabGroupID?
    /// The groups other windows hold, as `tabGroupsInOtherWindows` reports them.
    var groupsInOtherWindows: [HostedTabGroup] = []
    var selectTabGroupCalledWith: [(groupID: TabGroupID?, selectingTab: Bool)] = []
    var createTabGroupResult: TabGroupID?
    var createTabGroupCalledWith: [(name: String, tabIDs: [TabUUID])] = []
    var updateTabGroupCalledWith: [(groupID: TabGroupID, name: String)] = []
    var moveTabsCalledWith: [(tabIDs: [TabUUID], groupID: TabGroupID?)] = []

    var tabGroups: [TabGroup] {
        let selected = selectedTabGroupID
        let localIDs = Set(normalTabs.compactMap(tabGroupID(of:)))
        let localGroups = tabGroupManager?.groups.filter { localIDs.contains($0.id) || $0.id == selected } ?? []
        return localGroups + tabGroupsHeldByOtherWindows.map(\.group)
    }

    var tabsInSelectedTabGroup: [Tab] {
        normalTabs.filter { tabGroupID(of: $0) == selectedTabGroupID }
    }

    var tabsInCurrentGroup: [Tab] {
        guard let selectedTab else { return [] }
        guard !selectedTab.isPrivate else { return privateTabs }
        guard TabGroupsFeatureFlag.isEnabled, tabGroupManager != nil else { return normalTabs }
        let groupID = tabGroupID(of: selectedTab)
        return normalTabs.filter { tabGroupID(of: $0) == groupID }
    }

    var ungroupedTabCount: Int {
        normalTabs.filter { tabGroupID(of: $0) == nil }.count
    }

    var tabGroupsHeldByOtherWindows: [HostedTabGroup] {
        guard TabGroupsFeatureFlag.isMultiWindowEnabled, let tabGroupManager else { return [] }
        return groupsInOtherWindows.filter { !tabGroupManager.containsGroup($0.group.id) }
    }

    func tabGroupsInOtherWindows() -> [HostedTabGroup] {
        groupsInOtherWindows
    }

    func otherWindowHolding(_ groupID: TabGroupID) -> WindowUUID? {
        tabGroupsHeldByOtherWindows.first { $0.group.id == groupID }?.windowUUID
    }

    func tabGroupID(of tab: Tab) -> TabGroupID? {
        guard !tab.isPrivate, let groupID = tab.groupID, tabGroupManager?.containsGroup(groupID) == true else {
            return nil
        }
        return groupID
    }

    func tabGroupID(for tabID: TabUUID) -> TabGroupID? {
        normalTabs.first { $0.tabUUID == tabID }.flatMap(tabGroupID(of:))
    }

    func canMoveTabs(toGroup groupID: TabGroupID?) -> Bool {
        guard let groupID else { return true }
        return tabGroupManager?.containsGroup(groupID) == true
    }

    func groupIDForNewTab(after parent: Tab?) -> TabGroupID? {
        guard TabGroupsFeatureFlag.isEnabled, tabGroupManager != nil else { return nil }
        if let parent, !parent.isPrivate { return tabGroupID(of: parent) }
        if let selectedTab, !selectedTab.isPrivate { return tabGroupID(of: selectedTab) }
        return selectedTabGroupID
    }

    func deleteTabGroup(_ groupID: TabGroupID) throws {
        deletedTabGroupIDs.append(groupID)
    }

    func ungroupTabGroup(_ groupID: TabGroupID) throws {
        ungroupedTabGroupIDs.append(groupID)
    }

    func selectTabGroup(_ groupID: TabGroupID?, selectingTab: Bool) {
        selectTabGroupCalledWith.append((groupID, selectingTab))
        selectedTabGroupID = groupID
    }

    func createTabGroup(name: String, icon: TabGroupIcon, color: CodableColor, tabIDs: [TabUUID]) -> TabGroupID? {
        createTabGroupCalledWith.append((name, tabIDs))
        return createTabGroupResult
    }

    func updateTabGroup(_ groupID: TabGroupID, name: String, icon: TabGroupIcon, color: CodableColor) {
        updateTabGroupCalledWith.append((groupID, name))
    }

    func moveTabs(_ tabIDs: [TabUUID], toGroup groupID: TabGroupID?) {
        moveTabsCalledWith.append((tabIDs, groupID))
    }

    let windowUUID: WindowUUID
    var isRestoringTabs = false
    var tabRestoreHasFinished = false
    var selectedIndex = 0
    var selectedTab: Tab?
    var selectedTabUUID: UUID?
    // Use to return in getTabForUUID()
    var tabForUUID: Tab?
    // Maps tabUUID → Tab; takes precedence over `tabForUUID` for callers that need per-UUID lookups.
    var tabsByUUID: [TabUUID: Tab] = [:]

    var recentlyAccessedNormalTabs = [Tab]()

    var tabs = [Tab]()

    var lastSelectedTabs = [Tab]()
    var lastSelectedPreviousTabs = [Tab]()

    var count = 0
    var normalTabs = [Tab]()
    var privateTabs = [Tab]()

    var addTabsForURLsCalled = 0
    var skipTabRestoreCalled = 0
    var addTabsURLs: [URL] = []

    var removeTabsByURLCalled = 0
    var removeTabCalledWith: [TabUUID] = []
    var removeTabsCalledWith: [[Tab]] = []
    var removeAllTabsCalledWith: [Bool] = []

    var addedTabs: [Tab] = []
    var addedTabRequests: [URLRequest?] = []
    var addTabWasCalled = false
    var notifyCurrentTabDidFinishLoadingCalled = 0
    var commitChangesCalled = 0
    var selectTabExpectation: XCTestExpectation?

    nonisolated init(
        windowUUID: WindowUUID = WindowUUID.XCTestDefaultUUID
    ) {
        self.windowUUID = windowUUID
    }

    subscript(index: Int) -> Tab? {
        return tabs[index]
    }

    subscript(webView: WKWebView) -> Tab? {
        return tabs.first {
            $0.webView === webView
        }
    }

    func selectTab(_ tab: Tab?, previous: Tab?, immediatePreservation: Bool, updateLastExecutedTime: Bool) {
        if let tab = tab {
            lastSelectedTabs.append(tab)
            selectedTab = tab
        }

        if let previous = previous {
            lastSelectedPreviousTabs.append(previous)
        }

        selectTabExpectation?.fulfill()
    }

    func addDelegate(_ delegate: TabManagerDelegate) {}

    func setNavigationDelegate(_ delegate: WKNavigationDelegate) {}

    func removeDelegate(_ delegate: TabManagerDelegate, completion: (() -> Void)?) {}

    func addTabsForURLs(_ urls: [URL], zombie: Bool, shouldSelectTab: Bool, isPrivate: Bool) {
        addTabsForURLsCalled += 1
        addTabsURLs = urls
    }

    func reAddTabs(tabsToAdd: [Tab], previousTabUUID: String) {}

    func removeTabs(_ tabs: [Tab]) {
        removeTabsCalledWith.append(tabs)
    }

    func removeTab(_ tabUUID: TabUUID) {
        removeTabCalledWith.append(tabUUID)
    }

    func removeAllTabs(isPrivateMode: Bool) {
        removeAllTabsCalledWith.append(isPrivateMode)
    }

    func removeTabs(by urls: [URL]) {
        removeTabsByURLCalled += 1
    }

    func removeNormalTabsOlderThan(period: TabsDeletionPeriod, currentDate: Date) {}

    func clearAllTabsHistory() {}

    func commitChanges() {
        commitChangesCalled += 1
    }

    func willSwitchTabMode(leavingPBM: Bool) {}

    var reorderTabsCalledWith: [MoveTabData] = []
    var reorderTabIDsCalledWith: [[TabUUID]] = []
    func reorderTabs(isPrivate privateMode: Bool, fromIndex visibleFromIndex: Int, toIndex visibleToIndex: Int) {
        reorderTabsCalledWith.append(MoveTabData(originIndex: visibleFromIndex,
                                                 destinationIndex: visibleToIndex,
                                                 isPrivate: privateMode))
    }
    func reorderTabs(_ orderedTabIDs: [TabUUID]) {
        reorderTabIDsCalledWith.append(orderedTabIDs)
    }

    func preserveTabs(immediate: Bool) {}

    func restoreTabs() {}

    func skipTabRestore() {
        skipTabRestoreCalled += 1
    }

    func getTabForUUID(uuid: String) -> Tab? {
        if let match = tabsByUUID[uuid] { return match }
        return tabForUUID
    }

    func getTabForURL(_ url: URL) -> Tab? {
        return nil
    }

    func expireLoginAlerts() {}

    func addPopupForParentTab(profile: Profile, parentTab: Tab, configuration: WKWebViewConfiguration) -> Tab {
        return Tab(profile: profile, windowUUID: windowUUID)
    }

    func makeToastFromRecentlyClosedUrls(_ recentlyClosedTabs: [Tab],
                                         isPrivate: Bool,
                                         previousTabUUID: String) {}

    @discardableResult
    func addTab(_ request: URLRequest?,
                afterTab: Tab?,
                zombie: Bool,
                isPrivate: Bool,
                groupID: TabGroupID?
    ) -> Tab {
        addTabWasCalled = true
        addedTabRequests.append(request)
        let isHomePage = request?.url?.absoluteString == "internal://local/about/home"
        let tab = MockTab(
            profile: MockProfile.unmanaged(),
            isPrivate: isPrivate,
            groupID: groupID,
            windowUUID: windowUUID,
            isHomePage: isHomePage
        )
        addedTabs.append(tab)
        return tab
    }

    func backgroundRemoveAllTabs(isPrivate: Bool,
                                 didClearTabs: @escaping (_ tabsToRemove: [Tab],
                                                          _ isPrivate: Bool,
                                                          _ previousTabUUID: String) -> Void) {}

    func findRightOrLeftTab(forRemovedTab removedTab: Tab, withDeletedIndex deletedIndex: Int) -> Tab? {
        return nil
    }

    func notifyCurrentTabDidFinishLoading() {
        notifyCurrentTabDidFinishLoadingCalled += 1
    }

    var tabDidSetScreenshotCalls = 0
    func tabDidSetScreenshot(_ tab: Client.Tab) {
        tabDidSetScreenshotCalls += 1
    }
    func offloadBackgroundWebViews() async {}

    var tearDownWebViewsForProxyChangeCalled = 0
    func tearDownWebViewsForProxyChange() async {
        tearDownWebViewsForProxyChangeCalled += 1
    }

    var restoreSelectedTabForProxyChangeCalled = 0
    func restoreSelectedTabForProxyChange() {
        restoreSelectedTabForProxyChangeCalled += 1
    }

    var restoreScreenshotCalls: [Tab] = []
    func restoreScreenshot(for tab: Tab) {
        restoreScreenshotCalls.append(tab)
    }

    var tabDataForWindowMergeResult: [TabData] = []
    var tabDataForWindowMergeCalled = 0
    func tabDataForWindowMerge() -> [TabData] {
        tabDataForWindowMergeCalled += 1
        return tabDataForWindowMergeResult
    }

    var addedWindowMergeTabData: [TabData] = []
    var addTabsFromWindowMergeCalled = 0
    func addTabs(fromWindowMergeData tabDataList: [TabData]) {
        addTabsFromWindowMergeCalled += 1
        addedWindowMergeTabData = tabDataList
    }

    var tabGroupDataForWindowMergeResult: [TabGroupData] = []
    func tabGroupDataForWindowMerge() -> [TabGroupData] {
        return tabGroupDataForWindowMergeResult
    }

    var addedWindowMergeTabGroupData: [TabGroupData] = []
    var addTabGroupsFromWindowMergeCalledBeforeTabs: Bool?
    func addTabGroups(fromWindowMergeData tabGroupData: [TabGroupData]) {
        addTabGroupsFromWindowMergeCalledBeforeTabs = addTabsFromWindowMergeCalled == 0
        addedWindowMergeTabGroupData.append(contentsOf: tabGroupData)
    }

    var discardTabsMovedToAnotherWindowCalled = 0
    func discardTabsMovedToAnotherWindow() {
        discardTabsMovedToAnotherWindowCalled += 1
    }
}
