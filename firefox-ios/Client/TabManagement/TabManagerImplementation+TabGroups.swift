// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation

/// Which group a window shows, and the tab last used in each group.
struct TabGroupSelection: Equatable {
    /// The shown group, or nil for All Tabs.
    var groupID: TabGroupID?
    /// The normal tab whose group is shown, until a group is shown explicitly.
    var followedTabID: TabUUID?
    /// The last selected tab of each group, with nil for All Tabs.
    var lastSelectedTabs: [TabGroupID?: TabUUID] = [:]
}

extension TabManagerImplementation {
    var selectedTabGroupID: TabGroupID? {
        tabGroupSelection.groupID.flatMap { canMoveTabs(toGroup: $0) ? $0 : nil }
    }

    var tabGroups: [TabGroup] {
        let selected = selectedTabGroupID
        let localIDs = Set(normalTabs.compactMap(tabGroupID(of:)))
        let localGroups = tabGroupManager?.groups.filter { localIDs.contains($0.id) || $0.id == selected } ?? []
        return localGroups + tabGroupsHeldByOtherWindows.map(\.group)
    }

    var tabGroupsHeldByOtherWindows: [HostedTabGroup] {
        guard TabGroupsFeatureFlag.isMultiWindowEnabled, let tabGroupManager else { return [] }
        return tabGroupsInOtherWindows().filter { !tabGroupManager.containsGroup($0.group.id) }
    }

    var tabsInSelectedTabGroup: [Tab] {
        let selected = selectedTabGroupID
        return normalTabs.filter { tabGroupID(of: $0) == selected }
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

    /// The tab to select in the shown group: the one last used there, else its first tab.
    var preferredTabID: TabUUID? {
        let ids = tabsInSelectedTabGroup.map(\.tabUUID)
        let preferred = tabGroupSelection.lastSelectedTabs[selectedTabGroupID]
        return preferred.flatMap { ids.contains($0) ? $0 : nil } ?? ids.first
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

    func selectTabGroup(_ groupID: TabGroupID?, selectingTab: Bool) {
        guard TabGroupsFeatureFlag.isEnabled else { return }
        showTabGroup(groupID)
        if selectingTab { selectVisibleTab() }
    }

    @discardableResult
    func createTabGroup(name: String, icon: TabGroupIcon, color: CodableColor, tabIDs: [TabUUID]) -> TabGroupID? {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let tabGroupManager, tabGroupManager.isLoaded else { return nil }
        do {
            let groupID = try tabGroupManager.createGroup(title: title, color: color, icon: icon)
            assignTabs(tabIDs, to: groupID)
            showTabGroup(groupID)
            return groupID
        } catch {
            DefaultLogger.shared.log("Could not create tab group: \(error)", level: .warning, category: .tabs)
            return nil
        }
    }

    func updateTabGroup(_ groupID: TabGroupID, name: String, icon: TabGroupIcon, color: CodableColor) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        do {
            try tabGroupManager?.updateGroup(groupID, title: title, color: color, icon: icon)
        } catch {
            DefaultLogger.shared.log("Could not update tab group: \(error)", level: .warning, category: .tabs)
        }
    }

    func moveTabs(_ tabIDs: [TabUUID], toGroup groupID: TabGroupID?) {
        guard canMoveTabs(toGroup: groupID) else { return }
        assignTabs(tabIDs, to: groupID)
        guard let selectedTab, tabIDs.contains(selectedTab.tabUUID) else { return }
        followSelectedTab(selectedTab)
        selectTab(selectedTab)
    }

    /// Whether removing these tabs keeps the selection within the shown group.
    func usesTabGroups(toRemove tabs: [Tab]) -> Bool {
        TabGroupsFeatureFlag.isEnabled && tabGroupManager != nil && !tabs.isEmpty && !tabs.contains { $0.isPrivate }
    }

    /// Removes normal tabs. A removed selected tab is replaced by its parent when it was used last,
    /// else by its nearest neighbor in the same group, else by a new tab in that group.
    func removeTabsKeepingGroupSelection(_ tabs: [Tab]) {
        let selectedTab = self.selectedTab
        if let selectedTab, !selectedTab.isPrivate, tabs.contains(where: { $0 === selectedTab }) {
            showTabGroup(selectedTab.groupID)
        }
        let visibleIDs = tabsInSelectedTabGroup.map(\.tabUUID)
        let closingIDs = Set(tabs.map(\.tabUUID))
        let survivingVisibleTabs = normalTabs.filter {
            visibleIDs.contains($0.tabUUID) && !closingIDs.contains($0.tabUUID)
        }
        let preferredParent = mostRecentTab(inTabs: survivingVisibleTabs).flatMap { recent in
            recent === selectedTab?.parent ? recent : nil
        }
        var preferredIDs = [selectedTab?.tabUUID, preferredParent?.tabUUID].compactMap { $0 }
        if let selectedTab, let index = visibleIDs.firstIndex(of: selectedTab.tabUUID) {
            preferredIDs += visibleIDs.dropFirst(index + 1)
            preferredIDs += visibleIDs.prefix(index).reversed()
        }
        removeTabsWithoutSelecting(tabs)
        guard let selectedTab else { return }
        if let survivingTab = getTabForUUID(uuid: selectedTab.tabUUID) {
            guard self.selectedTab !== survivingTab else { return }
            selectTab(survivingTab, previous: selectedTab)
            return
        }
        selectVisibleTab(preferredIDs: preferredIDs,
                         previousTab: selectedTab,
                         updateLastExecutedTime: preferredParent != nil)
    }

    /// Shows the group of a selected normal tab and remembers the tab as the last used there.
    func followSelectedTab(_ tab: Tab?) {
        guard TabGroupsFeatureFlag.isEnabled, tabGroupManager != nil, let tab, !tab.isPrivate else { return }
        tabGroupSelection.followedTabID = tab.tabUUID
        refreshFollowedTabGroup()
    }

    /// Shows the current group of the followed tab, after its membership or the catalog changed.
    func refreshFollowedTabGroup() {
        guard let followedTabID = tabGroupSelection.followedTabID,
              let tab = normalTabs.first(where: { $0.tabUUID == followedTabID }) else { return }
        let groupID = tabGroupID(of: tab)
        tabGroupSelection.groupID = groupID
        tabGroupSelection.lastSelectedTabs[groupID] = followedTabID
    }

    private func showTabGroup(_ groupID: TabGroupID?) {
        guard canMoveTabs(toGroup: groupID) else { return }
        tabGroupSelection.followedTabID = nil
        tabGroupSelection.groupID = groupID
    }

    private func selectVisibleTab(preferredIDs: [TabUUID] = [],
                                  previousTab: Tab? = nil,
                                  updateLastExecutedTime: Bool = true) {
        let visibleIDs = Set(tabsInSelectedTabGroup.map(\.tabUUID))
        let preferredID = preferredIDs.first { visibleIDs.contains($0) } ?? preferredTabID
        if let preferredID, let tab = getTabForUUID(uuid: preferredID) {
            if (previousTab ?? selectedTab) !== tab {
                selectTab(tab, previous: previousTab, updateLastExecutedTime: updateLastExecutedTime)
            } else {
                followSelectedTab(tab)
            }
        } else {
            selectTab(addTab(nil, isPrivate: false, groupID: selectedTabGroupID), previous: previousTab)
        }
    }

    /// Moves live normal tabs of this window into `groupID`, or to All Tabs when it is nil.
    private func assignTabs(_ tabIDs: [TabUUID], to groupID: TabGroupID?) {
        let requested = Set(tabIDs)
        let moving = normalTabs.filter { requested.contains($0.tabUUID) && tabGroupID(of: $0) != groupID }
        guard !moving.isEmpty else { return }
        moving.forEach { $0.groupID = groupID }
        refreshFollowedTabGroup()
        preserveTabs()
    }
}
