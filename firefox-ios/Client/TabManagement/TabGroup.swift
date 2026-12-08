// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import TabDataStore

struct TabGroup: Codable, Equatable, Identifiable, Sendable {
    static let defaultColor = CodableColor(red: 0.20, green: 0.44, blue: 0.90)
    static let defaultIcon = TabGroupIcon.acorn(StandardImageIdentifiers.Large.tabStackFill)

    let id: TabGroupID
    var title: String
    var color: CodableColor
    var icon: TabGroupIcon

    init(id: TabGroupID = UUID(),
         title: String,
         color: CodableColor = TabGroup.defaultColor,
         icon: TabGroupIcon = TabGroup.defaultIcon) {
        self.id = id
        self.title = title
        self.color = color
        self.icon = icon
    }
}

/// A group held by an open window.
struct HostedTabGroup: Equatable {
    let group: TabGroup
    let windowUUID: WindowUUID
}

enum TabGroupIcon: Codable, Equatable, Hashable, Sendable {
    case acorn(String)
    case sfSymbol(String)
}

extension TabGroup {
    init(data: TabGroupData) {
        self.init(id: data.id,
                  title: data.title,
                  color: CodableColor(light: data.lightColor, dark: data.darkColor),
                  icon: TabGroupIcon(data: data.icon) ?? TabGroup.defaultIcon)
    }

    var data: TabGroupData {
        TabGroupData(id: id,
                     title: title,
                     lightColor: color.lightData,
                     darkColor: color.darkData,
                     icon: icon.data)
    }
}

extension TabGroupIcon {
    /// Returns nil for an icon style this version does not know.
    init?(data: TabGroupData.Icon) {
        switch data.style {
        case "acorn": self = .acorn(data.name)
        case "sfSymbol": self = .sfSymbol(data.name)
        default: return nil
        }
    }

    var data: TabGroupData.Icon {
        switch self {
        case .acorn(let name): TabGroupData.Icon(style: "acorn", name: name)
        case .sfSymbol(let name): TabGroupData.Icon(style: "sfSymbol", name: name)
        }
    }
}
