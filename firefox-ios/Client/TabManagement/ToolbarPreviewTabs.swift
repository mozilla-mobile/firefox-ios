// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Shared

/// The tabs whose screenshots the toolbar tabs button stacks beside the selected tab.
struct ToolbarPreviewTabs {
    let previous: Tab?
    let next: Tab?

    /// With Tab Groups, uses the nearest tab with a screenshot on each side, and fills an empty side with the
    /// second closest tab from the other side. Without Tab Groups, uses the selected tab's direct neighbours.
    /// Returns nil when there is no selected tab in the current group.
    @MainActor
    init?(tabManager: TabManager, requiresScreenshot: Bool = true) {
        guard let selectedTab = tabManager.selectedTab else { return nil }
        let tabs = tabManager.tabsInCurrentGroup
        guard let index = tabs.firstIndex(of: selectedTab) else { return nil }

        guard TabGroupsFeatureFlag.isEnabled else {
            previous = tabs[safe: index - 1]
            next = tabs[safe: index + 1]
            return
        }

        let needsScreenshot = requiresScreenshot && !selectedTab.isPrivate
        let earlierTabs = tabs[..<index].reversed().filter { !needsScreenshot || $0.screenshot != nil }
        let laterTabs = tabs[(index + 1)...].filter { !needsScreenshot || $0.screenshot != nil }

        previous = earlierTabs.first ?? laterTabs[safe: 1]
        next = laterTabs.first ?? earlierTabs[safe: 1]
    }
}
