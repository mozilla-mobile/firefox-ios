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

    static func tabsForSelectedTab(in tabManager: TabManager) -> [Tab] {
        guard let selectedTab = tabManager.selectedTab else { return [] }
        guard !selectedTab.isPrivate else { return tabManager.privateTabs }
        guard TabGroupsFeatureFlag.isEnabled, tabManager.tabGroupManager != nil else { return tabManager.normalTabs }
        return tabManager.normalTabs.filter { $0.groupID == selectedTab.groupID }
    }

    static func visibleNormalTabs(_ normalTabs: [Tab], for windowUUID: WindowUUID) -> [Tab] {
        guard let controller = controller(for: windowUUID) else { return normalTabs }
        let visibleIDs = Set(controller.visibleTabIDs(normalTabIDs: normalTabs.map(\.tabUUID)))
        return normalTabs.filter { visibleIDs.contains($0.tabUUID) }
    }
}
