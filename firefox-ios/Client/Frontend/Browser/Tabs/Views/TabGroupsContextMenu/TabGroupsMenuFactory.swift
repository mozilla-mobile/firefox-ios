// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit

/// Builds the destinations shared by the group menus: ungrouped tabs, then each group, then `newGroup`,
/// each in its own inline section. Each menu keeps its own title and decides what selecting a destination does.
@MainActor
enum TabGroupsMenuFactory {
    /// A `nil` destination is the ungrouped tabs.
    static func destinations(groups: [TabGroup],
                             ungroupedCount: Int,
                             newGroup: UIAction,
                             isCurrent: (TabGroupID?) -> Bool = { _ in false },
                             canSelect: (TabGroupID?) -> Bool = { _ in true },
                             identifier: (TabGroupID?) -> String? = { _ in nil },
                             onSelect: @escaping @MainActor (TabGroupID?) -> Void) -> [UIMenuElement] {
        func action(_ destination: TabGroupID?, title: String, image: UIImage?) -> UIAction {
            UIAction(title: title,
                     image: image,
                     identifier: identifier(destination).map { UIAction.Identifier($0) },
                     attributes: canSelect(destination) ? [] : .disabled,
                     state: isCurrent(destination) ? .on : .off) { _ in onSelect(destination) }
        }
        let ungrouped = action(nil,
                               title: String(format: .TabGroups.UngroupedTabsTitle, ungroupedCount.formatted()),
                               image: UIImage(named: StandardImageIdentifiers.Large.deviceMobileGradient)?
                                   .withRenderingMode(.alwaysOriginal))
        let groupActions = groups.map {
            action($0.id, title: $0.title, image: $0.icon.badgeImage(color: $0.color.uiColor))
        }
        return [UIMenu(options: .displayInline, children: [ungrouped]),
                UIMenu(options: .displayInline, children: groupActions),
                UIMenu(options: .displayInline, children: [newGroup])]
    }
}
