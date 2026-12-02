// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

@MainActor
enum TabGroupsToolbarButtonViewModel {
    private static let badges = NSCache<NSUUID, CachedBadge>()
    private static var drawnButtons = [WindowUUID: DrawnButton]()

    /// Whether the group badge or count last drawn for this window no longer matches its tab groups.
    static func needsRedraw(for windowUUID: WindowUUID,
                            windowManager: WindowManager = AppContainer.shared.resolve()) -> Bool {
        guard TabGroupsFeatureFlag.isEnabled,
              let drawn = drawnButtons[windowUUID],
              let tabManager = groupedTabManager(for: windowUUID, windowManager: windowManager) else { return false }
        return drawn != DrawnButton(tabManager)
    }

    static func configure(_ action: ToolbarActionConfiguration,
                          for windowUUID: WindowUUID,
                          windowManager: WindowManager = AppContainer.shared.resolve()) -> ToolbarActionConfiguration {
        guard TabGroupsFeatureFlag.isEnabled, action.actionType == .tabs else { return action }
        guard action.badgeImageName == nil,
              let tabManager = groupedTabManager(for: windowUUID, windowManager: windowManager) else {
            drawnButtons[windowUUID] = nil
            return action
        }
        let group = tabManager.tabGroups.first { $0.id == tabManager.selectedTabGroupID }
        let count = tabManager.tabsInSelectedTabGroup.count
        drawnButtons[windowUUID] = DrawnButton(group: group, count: count)
        var configured = action
        configured.iconName = nil
        configured.usesFramedTabThumbnails = true
        configured.numberOfTabs = count
        configured.largeContentTitle = count > 99
            ? .Toolbars.TabsButtonOverflowLargeContentTitle
            : String(format: .Toolbars.TabsButtonLargeContentTitle, NSNumber(value: count))
        guard let group else { return configured }
        let key = group.id as NSUUID
        let badge: CachedBadge
        if let cached = badges.object(forKey: key),
           cached.icon == group.icon,
           cached.color == group.color,
           cached.image.scale == UIGraphicsImageRendererFormat.default().scale {
            badge = cached
        } else {
            badge = CachedBadge(icon: group.icon, color: group.color)
            badges.setObject(badge, forKey: key)
        }
        configured.bottomLeadingBadgeImage = badge.image
        configured.bottomLeadingBadgeShadowColor = badge.shadowColor
        return configured
    }

    /// The tabs whose screenshots the tabs button stacks, or nil when no tab is selected.
    static func toolbarPreviewTabs(in tabManager: TabManager,
                                   requiresScreenshot: Bool = true) -> (previous: Tab?, next: Tab?)? {
        guard let selectedTab = tabManager.selectedTab else { return nil }
        return toolbarPreviews(around: selectedTab, in: tabManager.tabsInCurrentGroup) {
            !requiresScreenshot || selectedTab.isPrivate || $0.screenshot != nil
        }
    }

    /// Prefer the nearest usable item on each side, then fill an empty slot from the other side.
    static func toolbarPreviews<Item: Equatable>(around selected: Item,
                                                 in items: [Item],
                                                 isUsable: @escaping (Item) -> Bool = { _ in true })
    -> (previous: Item?, next: Item?)? {
        guard let index = items.firstIndex(of: selected) else { return nil }
        guard TabGroupsFeatureFlag.isEnabled else { return (items[safe: index - 1], items[safe: index + 1]) }

        let earlier = items[..<index].reversed().lazy.filter(isUsable)
        let later = items[(index + 1)...].lazy.filter(isUsable)
        return (earlier.first ?? later.dropFirst().first, later.first ?? earlier.dropFirst().first)
    }

    private static func groupedTabManager(for windowUUID: WindowUUID, windowManager: WindowManager) -> TabManager? {
        guard let tabManager = windowManager.windows[windowUUID]?.tabManager,
              tabManager.tabGroupManager != nil else { return nil }
        return tabManager
    }

    /// What the tabs button shows: the selected group's badge and the tab count.
    private struct DrawnButton: Equatable {
        let groupID: TabGroupID?
        let icon: TabGroupIcon?
        let color: CodableColor?
        let count: Int

        init(group: TabGroup?, count: Int) {
            groupID = group?.id
            icon = group?.icon
            color = group?.color
            self.count = count
        }

        @MainActor
        init(_ tabManager: TabManager) {
            self.init(group: tabManager.tabGroups.first { $0.id == tabManager.selectedTabGroupID },
                      count: tabManager.tabsInSelectedTabGroup.count)
        }
    }

    @MainActor
    private final class CachedBadge {
        let icon: TabGroupIcon
        let color: CodableColor
        let image: UIImage
        let shadowColor: UIColor

        init(icon: TabGroupIcon, color: CodableColor) {
            self.icon = icon
            self.color = color
            shadowColor = color.uiColor
            image = icon.badgeImage(color: shadowColor)
        }
    }
}
