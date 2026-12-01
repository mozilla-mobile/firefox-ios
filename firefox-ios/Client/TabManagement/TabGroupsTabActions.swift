// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common

@MainActor
struct TabGroupsTabActions {
    let controller: TabGroupsController
    let tabManager: TabManager

    func openGroup(_ groupID: TabGroupID?, selectingTab: Bool = true) async throws -> WindowUUID {
        let selectionRevision = controller.beginSelectionRequest()
        let selectedTab = tabManager.selectedTab
        let host: WindowUUID
        if let groupID {
            host = try await tabManager.openTabGroup(groupID)
        } else {
            try await tabManager.restoreTabGroupMembership()
            host = tabManager.windowUUID
        }
        guard TabGroupsFeatureFlag.isEnabled, controller.selectionRevision == selectionRevision,
              tabManager.selectedTab === selectedTab else {
            return tabManager.windowUUID
        }
        guard host == tabManager.windowUUID else { return host }
        controller.selectGroup(id: groupID)
        if selectingTab { selectVisibleTab() }
        return tabManager.windowUUID
    }

    func closeTabs(_ tabs: [Tab]) {
        guard !tabs.isEmpty else { return }
        let selectedTab = tabManager.selectedTab
        if let selectedTab, !selectedTab.isPrivate,
           tabs.contains(where: { $0.tabUUID == selectedTab.tabUUID }) {
            controller.selectGroup(id: selectedTab.groupID)
        }
        let visibleIDs = controller.visibleTabIDs(normalTabIDs: tabManager.normalTabs.map(\.tabUUID))
        let closingIDs = Set(tabs.map(\.tabUUID))
        let survivingVisibleTabs = tabManager.normalTabs.filter {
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
        tabManager.removeTabs(tabs)
        controller.reconcile(normalTabIDs: tabManager.normalTabs.map(\.tabUUID))
        guard let selectedTab else { return }
        if let survivingTab = tabManager.getTabForUUID(uuid: selectedTab.tabUUID) {
            guard tabManager.selectedTab !== survivingTab else { return }
            tabManager.selectTab(survivingTab, previous: selectedTab)
            return
        }
        selectVisibleTab(preferredIDs: preferredIDs,
                         previousTab: selectedTab,
                         updateLastExecutedTime: preferredParent != nil)
    }

    private func selectVisibleTab(preferredIDs: [TabUUID] = [],
                                  previousTab: Tab? = nil,
                                  updateLastExecutedTime: Bool = true) {
        let normalIDs = tabManager.normalTabs.map(\.tabUUID)
        controller.reconcile(normalTabIDs: normalIDs)
        let visibleIDs = Set(controller.visibleTabIDs(normalTabIDs: normalIDs))
        let preferredID = preferredIDs.first { visibleIDs.contains($0) }
            ?? controller.preferredTabID(normalTabIDs: normalIDs)
        if let preferredID, let tab = tabManager.getTabForUUID(uuid: preferredID) {
            if (previousTab ?? tabManager.selectedTab) !== tab {
                tabManager.selectTab(tab, previous: previousTab, updateLastExecutedTime: updateLastExecutedTime)
            } else {
                controller.followSelectedTab(tab)
            }
            controller.recordSelectedTab(preferredID, normalTabIDs: normalIDs)
        } else {
            let tab = tabManager.addTab(nil, isPrivate: false, groupID: controller.state.selectedGroupID)
            tabManager.selectTab(tab, previous: previousTab)
            controller.recordSelectedTab(tab.tabUUID, normalTabIDs: tabManager.normalTabs.map(\.tabUUID))
        }
    }

    func moveTab(_ tabID: TabUUID, to groupID: UUID?) {
        let normalIDs = tabManager.normalTabs.map(\.tabUUID)
        if tabManager.selectedTab?.tabUUID == tabID {
            controller.moveTabs([tabID], to: groupID, normalTabIDs: normalIDs)
            if let tab = tabManager.getTabForUUID(uuid: tabID) {
                tabManager.selectTab(tab)
            }
        } else {
            controller.assignTab(tabID, to: groupID, normalTabIDs: normalIDs)
        }
    }
}
