// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common

@MainActor
enum TabGroupsSessionStore {
    private static var controllers = [WindowUUID: TabGroupsController]()

    static func controller(for windowUUID: WindowUUID, tabManager: TabManager? = nil) -> TabGroupsController? {
        guard TabGroupsFeatureFlag.isEnabled else { return nil }
        let windows: WindowManager = AppContainer.shared.resolve()
        let manager = tabManager ?? windows.windows[windowUUID]?.tabManager ?? controllers[windowUUID]?.tabManager
        guard let manager, let groups = manager.tabGroupManager else {
            controllers[windowUUID] = nil
            return nil
        }
        if let controller = controllers[windowUUID], controller.groupManager === groups {
            controller.tabManager = manager
            return controller
        }
        let controller = TabGroupsController(groupManager: groups, windowUUID: windowUUID, tabManager: manager)
        controllers[windowUUID] = controller
        return controller
    }

    static func removeController(for windowUUID: WindowUUID) {
        controllers[windowUUID] = nil
    }

    static func closeTab(_ tab: Tab, in tabManager: TabManager) {
        if !tab.isPrivate, let controller = controller(for: tabManager.windowUUID, tabManager: tabManager) {
            TabGroupsTabActions(controller: controller, tabManager: tabManager).closeTabs([tab])
        } else {
            tabManager.removeTab(tab.tabUUID)
        }
    }

    static func groupIDForNewBrowserTab(in tabManager: TabManager, parentTab: Tab? = nil) -> TabGroupID? {
        guard TabGroupsFeatureFlag.isEnabled, tabManager.tabGroupManager != nil else { return nil }
        if let parentTab { return knownGroupID(of: parentTab, in: tabManager) }
        if let selectedTab = tabManager.selectedTab, !selectedTab.isPrivate {
            return knownGroupID(of: selectedTab, in: tabManager)
        }
        return controller(for: tabManager.windowUUID, tabManager: tabManager)?.state.selectedGroupID
    }

    static func tabsForSelectedTab(in tabManager: TabManager) -> [Tab] {
        guard let selectedTab = tabManager.selectedTab else { return [] }
        guard !selectedTab.isPrivate else { return tabManager.privateTabs }
        guard TabGroupsFeatureFlag.isEnabled, tabManager.tabGroupManager != nil else { return tabManager.normalTabs }
        let groupID = knownGroupID(of: selectedTab, in: tabManager)
        return tabManager.normalTabs.filter { knownGroupID(of: $0, in: tabManager) == groupID }
    }

    /// The tab's group, or nil when the tab is private or its group is not in the loaded catalog.
    static func knownGroupID(of tab: Tab, in tabManager: TabManager) -> TabGroupID? {
        guard !tab.isPrivate, let groupID = tab.groupID,
              tabManager.tabGroupManager?.containsGroup(groupID) == true else { return nil }
        return groupID
    }
}
