// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

@MainActor
enum TabGroupsToolbarButtonViewModel {
    private static let badges = NSCache<NSUUID, CachedBadge>()

    static func configure(_ action: ToolbarActionConfiguration,
                          configuration: TabGroupsToolbarButtonConfiguration?) -> ToolbarActionConfiguration {
        guard let configuration,
              action.actionType == .tabs,
              action.badgeImageName == nil else { return action }
        var configured = action
        configured.iconName = nil
        configured.usesFramedTabThumbnails = true
        guard let group = configuration.selectedGroup else { return configured }
        configured.a11yLabel = String(format: .TabGroups.Accessibility.TabsButtonInGroup, group.title)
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
