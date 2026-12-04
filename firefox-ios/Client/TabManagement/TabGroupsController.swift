// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common

struct TabGroupsWindowState: Equatable {
    var groups: [TabGroup]
    var selectedGroupID: TabGroupID?
}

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
    private(set) var selectionRevision = 0
    var onChange: ((TabGroupsWindowState) -> Void)?

    var state: TabGroupsWindowState {
        let selected = selectedGroupID.flatMap { id in
            groupManager.activeWindow(for: id) == windowUUID ? id : nil
        }
        return TabGroupsWindowState(groups: groupManager.groups, selectedGroupID: selected)
    }

    init(groupManager: any TabGroupManaging, windowUUID: WindowUUID, tabManager: TabManager? = nil) {
        self.groupManager = groupManager
        self.windowUUID = windowUUID
        self.tabManager = tabManager
        super.init()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(groupsChanged),
                                               name: TabGroupManager.didChange,
                                               object: groupManager)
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
              previousTab !== selectedTab || state.selectedGroupID == selectedTab.groupID else { return }
        if previousTab !== selectedTab { beginSelectionRequest() }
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
        selectedGroupID = groupManager.groupID(for: followedNormalTabID)
        recordSelectedTab(followedNormalTabID, normalTabIDs: tabManager?.normalTabs.map(\.tabUUID) ?? [])
    }

    @objc private func groupsChanged() {
        guard TabGroupsFeatureFlag.isEnabled, !isUpdating else { return }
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

    @discardableResult
    func createGroup(name: String,
                     icon: TabGroupIcon = TabGroup.defaultIcon,
                     color: CodableColor = Constants.defaultColor,
                     tabIDs: [TabUUID] = [],
                     normalTabIDs: [TabUUID]) -> TabGroupID? {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, groupManager.isLoaded else { return nil }
        beginSelectionRequest()
        var id: TabGroupID?
        update {
            let created = try groupManager.createGroup(title: title, color: color, icon: icon)
            _ = try groupManager.openGroup(created, in: windowUUID)
            try groupManager.moveTabs(liveTabs(tabIDs, normalTabIDs: normalTabIDs), to: created)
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

    func deleteGroup(id: TabGroupID) async {
        guard let tabManager else { return }
        beginSelectionRequest()
        do {
            try await tabManager.deleteTabGroup(id)
            if selectedGroupID == id { selectedGroupID = nil }
            onChange?(state)
        } catch {
            DefaultLogger.shared.log("Could not delete tab group: \(error)", level: .warning, category: .tabs)
        }
    }

    func ungroup(id: TabGroupID) {
        guard let tabManager, groupManager.activeWindow(for: id) == windowUUID else { return }
        beginSelectionRequest()
        update {
            try groupManager.moveTabs(tabManager.normalTabs.filter { $0.groupID == id }, to: nil)
            try groupManager.deleteGroup(id)
            if selectedGroupID == id { selectedGroupID = nil }
        }
    }

    func selectGroup(id: TabGroupID?) {
        if let id, groupManager.activeWindow(for: id) != windowUUID { return }
        beginSelectionRequest()
        followedNormalTabID = nil
        selectedGroupID = id
        onChange?(state)
    }

    @discardableResult
    func beginSelectionRequest() -> Int {
        selectionRevision += 1
        return selectionRevision
    }

    func canMoveTabs(to groupID: TabGroupID?) -> Bool {
        guard let groupID else { return true }
        guard groupManager.groups.contains(where: { $0.id == groupID }) else { return false }
        if let owner = groupManager.activeWindow(for: groupID) {
            return owner == windowUUID
        }
        return groupManager.tabIDs(in: groupID).isEmpty
    }

    func assignTab(_ tabID: TabUUID, to groupID: TabGroupID?, normalTabIDs: [TabUUID]) {
        update { try groupManager.moveTabs(liveTabs([tabID], normalTabIDs: normalTabIDs), to: groupID) }
    }

    func moveTabs(_ tabIDs: [TabUUID], to groupID: TabGroupID?, normalTabIDs: [TabUUID]) {
        let tabs = liveTabs(tabIDs, normalTabIDs: normalTabIDs)
        guard let lastTab = tabs.last else { return }
        beginSelectionRequest()
        update {
            try groupManager.moveTabs(tabs, to: groupID)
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
        if let id = groupManager.groupID(for: tabID) {
            lastSelectedTabs[id] = tabID
        } else {
            lastSelectedUngroupedTabID = tabID
        }
    }

    func visibleTabIDs(normalTabIDs: [TabUUID]) -> [TabUUID] {
        let selected = state.selectedGroupID
        return normalTabIDs.filter { groupManager.groupID(for: $0) == selected }
    }

    func preferredTabID(normalTabIDs: [TabUUID]) -> TabUUID? {
        let ids = visibleTabIDs(normalTabIDs: normalTabIDs)
        let preferred = state.selectedGroupID.flatMap { lastSelectedTabs[$0] } ?? lastSelectedUngroupedTabID
        return preferred.flatMap { ids.contains($0) ? $0 : nil } ?? ids.first
    }

    private func liveTabs(_ tabIDs: [TabUUID], normalTabIDs: [TabUUID]) -> [Tab] {
        let requested = Set(tabIDs)
        return tabManager?.normalTabs.filter { requested.contains($0.tabUUID) && normalTabIDs.contains($0.tabUUID) } ?? []
    }
}
