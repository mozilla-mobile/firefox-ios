// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

@MainActor
enum TabGroupsToolbarButtonViewModel {
    private static let badges = NSCache<NSUUID, CachedBadge>()

    static func configure(_ action: ToolbarActionConfiguration,
                          for windowUUID: WindowUUID,
                          normalTabIDs: [TabUUID]? = nil) -> ToolbarActionConfiguration {
        guard TabGroupsFeatureFlag.isEnabled,
              action.actionType == .tabs,
              action.badgeImageName == nil,
              let controller = TabGroupsSessionStore.controller(for: windowUUID) else { return action }
        let state = controller.state
        let group = state.groups.first { $0.id == state.selectedGroupID }
        let liveTabIDs = normalTabIDs ?? controller.tabManager?.normalTabs.map(\.tabUUID)
        let count = liveTabIDs.map { controller.visibleTabIDs(normalTabIDs: $0).count } ?? action.numberOfTabs ?? 0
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
