// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common

struct TabGroupsWindowState: Equatable {
    var groups: [TabGroup]
    var selectedGroupID: TabGroupID?
}

/// Tracks which group a window shows and changes the membership of that window's live tabs.
/// A window lists the groups its own tabs belong to. With multi-window Tab Groups it also lists
/// the groups of other open windows, but only the window holding a group's tabs can show it.
@MainActor
final class TabGroupsController: NSObject, TabManagerDelegate {
    private enum Constants {
        static let defaultColor = CodableColor(red: 0.96, green: 0.38, blue: 0.16)
    }

    let groupManager: any TabGroupManaging
    let windowUUID: WindowUUID
    weak var tabManager: TabManager? {
        didSet {
            guard oldValue !== tabManager else { return }
            oldValue?.removeDelegate(self, completion: nil)
            observeTabManager()
        }
    }
    private var selectedGroupID: TabGroupID?
    private var followedNormalTabID: TabUUID?
    private var lastSelectedTabs: [TabGroupID: TabUUID] = [:]
    private var lastSelectedUngroupedTabID: TabUUID?
    private var isUpdating = false
    var onChange: ((TabGroupsWindowState) -> Void)?

    var state: TabGroupsWindowState {
        let selected = selectedGroupID.flatMap { canMoveTabs(to: $0) ? $0 : nil }
        let localGroupIDs = Set(groupIDsByTab().values)
        let groups = groupManager.groups.filter { localGroupIDs.contains($0.id) || $0.id == selected }
        return TabGroupsWindowState(groups: groups + groupsInOtherWindows().map(\.group), selectedGroupID: selected)
    }

    init(groupManager: any TabGroupManaging, windowUUID: WindowUUID, tabManager: TabManager? = nil) {
        self.groupManager = groupManager
        self.windowUUID = windowUUID
        self.tabManager = tabManager
        super.init()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(groupsChanged(_:)),
                                               name: TabGroupManager.didChange,
                                               object: nil)
        observeTabManager()
    }

    private func observeTabManager() {
        guard let tabManager else { return }
        tabManager.addDelegate(self)
        let selectedTab = tabManager.selectedTab
        followSelectedTab(selectedTab?.isPrivate == true ? mostRecentTab(inTabs: tabManager.normalTabs) : selectedTab)
    }

    func tabManager(_ tabManager: TabManager,
                    didSelectedTabChange selectedTab: Tab,
                    previousTab: Tab?,
                    isRestoring: Bool) {
        guard tabManager === self.tabManager,
              previousTab !== selectedTab || state.selectedGroupID == groupID(for: selectedTab.tabUUID) else { return }
        followSelectedTab(selectedTab)
    }

    func followSelectedTab(_ tab: Tab?) {
        guard TabGroupsFeatureFlag.isEnabled, let tab, !tab.isPrivate else { return }
        followedNormalTabID = tab.tabUUID
        refreshFollowedGroup()
        if !isUpdating { onChange?(state) }
    }

    private func refreshFollowedGroup() {
        guard let followedNormalTabID else { return }
        selectedGroupID = groupID(for: followedNormalTabID)
        recordSelectedTab(followedNormalTabID, normalTabIDs: tabManager?.normalTabs.map(\.tabUUID) ?? [])
    }

    /// Follows this window's groups, and with multi-window Tab Groups the other windows' groups too.
    @objc private func groupsChanged(_ notification: Notification) {
        guard TabGroupsFeatureFlag.isEnabled, !isUpdating,
              notification.object as AnyObject? === groupManager || TabGroupsFeatureFlag.isMultiWindowEnabled
        else { return }
        refreshFollowedGroup()
        onChange?(state)
    }

    private func update(_ operation: () throws -> Void) {
        isUpdating = true
        defer {
            isUpdating = false
            refreshFollowedGroup()
            onChange?(state)
        }
        do { try operation() } catch {
            DefaultLogger.shared.log("Could not update tab group: \(error)", level: .warning, category: .tabs)
        }
    }

    /// The group of a live normal tab in this window, ignoring groups missing from the catalog.
    func groupID(for tabID: TabUUID) -> TabGroupID? {
        guard let tab = tabManager?.normalTabs.first(where: { $0.tabUUID == tabID }) else { return nil }
        return knownGroupID(of: tab)
    }

    @discardableResult
    func createGroup(name: String,
                     icon: TabGroupIcon = TabGroup.defaultIcon,
                     color: CodableColor = Constants.defaultColor,
                     tabIDs: [TabUUID] = [],
                     normalTabIDs: [TabUUID]) -> TabGroupID? {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, groupManager.isLoaded else { return nil }
        var id: TabGroupID?
        update {
            let created = try groupManager.createGroup(title: title, color: color, icon: icon)
            try assign(liveTabs(tabIDs, normalTabIDs: normalTabIDs), to: created)
            followedNormalTabID = nil
            selectedGroupID = created
            id = created
        }
        return id
    }

    func updateGroup(id: TabGroupID, name: String, icon: TabGroupIcon, color: CodableColor) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        update { try groupManager.updateGroup(id, title: title, color: color, icon: icon) }
    }

    func deleteGroup(id: TabGroupID) {
        guard let tabManager else { return }
        do {
            try tabManager.deleteTabGroup(id)
            if selectedGroupID == id { selectedGroupID = nil }
            onChange?(state)
        } catch {
            DefaultLogger.shared.log("Could not delete tab group: \(error)", level: .warning, category: .tabs)
        }
    }

    func ungroup(id: TabGroupID) {
        guard let tabManager else { return }
        do {
            try tabManager.ungroupTabGroup(id)
            if selectedGroupID == id { selectedGroupID = nil }
            refreshFollowedGroup()
            onChange?(state)
        } catch {
            DefaultLogger.shared.log("Could not ungroup tab group: \(error)", level: .warning, category: .tabs)
        }
    }

    func selectGroup(id: TabGroupID?) {
        if let id, !canMoveTabs(to: id) { return }
        followedNormalTabID = nil
        selectedGroupID = id
        onChange?(state)
    }

    func canMoveTabs(to groupID: TabGroupID?) -> Bool {
        guard let groupID else { return true }
        return groupManager.containsGroup(groupID)
    }

    /// The other open window holding the group. Always nil without multi-window Tab Groups.
    func otherWindowHolding(_ groupID: TabGroupID) -> WindowUUID? {
        groupsInOtherWindows().first { $0.group.id == groupID }?.windowUUID
    }

    private func groupsInOtherWindows() -> [HostedTabGroup] {
        guard TabGroupsFeatureFlag.isMultiWindowEnabled, let tabManager else { return [] }
        return tabManager.tabGroupsInOtherWindows().filter { !groupManager.containsGroup($0.group.id) }
    }

    func assignTab(_ tabID: TabUUID, to groupID: TabGroupID?, normalTabIDs: [TabUUID]) {
        update { try assign(liveTabs([tabID], normalTabIDs: normalTabIDs), to: groupID) }
    }

    func moveTabs(_ tabIDs: [TabUUID], to groupID: TabGroupID?, normalTabIDs: [TabUUID]) {
        let tabs = liveTabs(tabIDs, normalTabIDs: normalTabIDs)
        guard let lastTab = tabs.last else { return }
        update {
            try assign(tabs, to: groupID)
            followedNormalTabID = nil
            selectedGroupID = groupID
            recordSelectedTab(lastTab.tabUUID, normalTabIDs: normalTabIDs)
        }
    }

    func reconcile(normalTabIDs: [TabUUID]) {
        lastSelectedTabs = lastSelectedTabs.filter { normalTabIDs.contains($0.value) }
        if let id = lastSelectedUngroupedTabID, !normalTabIDs.contains(id) { lastSelectedUngroupedTabID = nil }
    }

    func recordSelectedTab(_ tabID: TabUUID, normalTabIDs: [TabUUID]) {
        guard normalTabIDs.contains(tabID) else { return }
        if let id = groupID(for: tabID) {
            lastSelectedTabs[id] = tabID
        } else {
            lastSelectedUngroupedTabID = tabID
        }
    }

    /// The number of this window's normal tabs shown in All Tabs.
    var ungroupedTabCount: Int {
        (tabManager?.normalTabs ?? []).filter { knownGroupID(of: $0) == nil }.count
    }

    func visibleTabIDs(normalTabIDs: [TabUUID]) -> [TabUUID] {
        let selected = state.selectedGroupID
        let groupIDs = groupIDsByTab()
        return normalTabIDs.filter { groupIDs[$0] == selected }
    }

    func preferredTabID(normalTabIDs: [TabUUID]) -> TabUUID? {
        let ids = visibleTabIDs(normalTabIDs: normalTabIDs)
        let preferred = state.selectedGroupID.flatMap { lastSelectedTabs[$0] } ?? lastSelectedUngroupedTabID
        return preferred.flatMap { ids.contains($0) ? $0 : nil } ?? ids.first
    }

    /// Moves live normal tabs of this window into `groupID`, or to All Tabs when it is nil.
    /// Every tab moves or none does.
    private func assign(_ tabs: [Tab], to groupID: TabGroupID?) throws {
        guard groupManager.isLoaded else { throw TabGroupManager.GroupError.notLoaded }
        if let groupID {
            guard groupManager.containsGroup(groupID) else { throw TabGroupManager.GroupError.unknownGroup }
        }
        let moving = tabs.filter { !$0.isPrivate && knownGroupID(of: $0) != groupID }
        guard !moving.isEmpty else { return }
        moving.forEach { $0.groupID = groupID }
        tabManager?.preserveTabs()
        NotificationCenter.default.post(name: TabGroupManager.didChange, object: groupManager)
    }

    private func knownGroupID(of tab: Tab) -> TabGroupID? {
        guard let groupID = tab.groupID, groupManager.containsGroup(groupID) else { return nil }
        return groupID
    }

    private func groupIDsByTab() -> [TabUUID: TabGroupID] {
        let pairs = (tabManager?.normalTabs ?? []).compactMap { tab in knownGroupID(of: tab).map { (tab.tabUUID, $0) } }
        return Dictionary(pairs, uniquingKeysWith: { first, _ in first })
    }

    private func liveTabs(_ tabIDs: [TabUUID], normalTabIDs: [TabUUID]) -> [Tab] {
        let requested = Set(tabIDs)
        return tabManager?.normalTabs.filter { requested.contains($0.tabUUID) && normalTabIDs.contains($0.tabUUID) } ?? []
    }
}
