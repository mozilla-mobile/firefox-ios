// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// What the toolbar tabs button shows when Tab Groups drives it: the tab count and the badge of the selected group.
struct TabGroupsToolbarButtonState: Equatable, Sendable {
    let tabCount: Int
    let selectedGroup: TabGroup?

    init(tabCount: Int, selectedGroup: TabGroup?) {
        self.tabCount = tabCount
        self.selectedGroup = selectedGroup
    }

    /// Returns nil when Tab Groups doesn't drive the tabs button for this tab manager.
    @MainActor
    init?(tabManager: TabManager) {
        guard TabGroupsFeatureFlag.isEnabled, tabManager.tabGroupManager != nil else { return nil }

        tabCount = tabManager.tabsInSelectedTabGroup.count
        selectedGroup = tabManager.tabGroups.first { $0.id == tabManager.selectedTabGroupID }
    }
}
