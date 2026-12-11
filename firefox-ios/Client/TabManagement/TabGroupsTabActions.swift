// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common
import UIKit

/// Brings another app window to the foreground.
@MainActor
protocol TabGroupsWindowActivating {
    func activateWindow(_ windowUUID: WindowUUID)
}

@MainActor
struct SceneTabGroupsWindowActivator: TabGroupsWindowActivating {
    func activateWindow(_ windowUUID: WindowUUID) {
        guard let scene = UIApplication.shared.connectedScenes.first(where: {
            ($0.delegate as? SceneDelegate)?.sceneCoordinator?.windowUUID == windowUUID
        }) else { return }
        UIApplication.shared.requestSceneSessionActivation(scene.session, userActivity: nil, options: nil) { error in
            DefaultLogger.shared.log("Could not activate tab group window: \(error)", level: .warning, category: .tabs)
        }
    }
}

@MainActor
struct TabGroupsTabActions {
    let controller: TabGroupsController
    let tabManager: TabManager
    var windowActivator: TabGroupsWindowActivating = SceneTabGroupsWindowActivator()

    /// Shows the group in this window. With multi-window Tab Groups, a group held by another open
    /// window is shown there instead, and that window comes to the foreground.
    func openGroup(_ groupID: TabGroupID?, selectingTab: Bool = true) {
        guard TabGroupsFeatureFlag.isEnabled else { return }
        if let groupID, let host = controller.otherWindowHolding(groupID) {
            openGroup(groupID, inWindow: host)
            return
        }
        controller.selectGroup(id: groupID)
        if selectingTab { selectVisibleTab() }
    }

    private func openGroup(_ groupID: TabGroupID, inWindow host: WindowUUID) {
        let windows: WindowManager = AppContainer.shared.resolve()
        guard let hostManager = windows.windows[host]?.tabManager,
              let hostController = TabGroupsSessionStore.controller(for: host, tabManager: hostManager) else { return }
        // Switching a window out of private browsing can close its private tabs, so that window only comes forward.
        if hostManager.selectedTab?.isPrivate != true {
            let hostActions = TabGroupsTabActions(controller: hostController,
                                                  tabManager: hostManager,
                                                  windowActivator: windowActivator)
            hostActions.openGroup(groupID)
        }
        windowActivator.activateWindow(host)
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
