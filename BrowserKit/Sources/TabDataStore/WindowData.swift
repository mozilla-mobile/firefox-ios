// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

public struct WindowData: Codable, Sendable {
    public let id: UUID
    public let activeTabId: UUID
    public let tabData: [TabData]
    /// The window's tab groups. Tabs join a group through `TabData.groupID`.
    public let tabGroupData: [TabGroupData]

    /// Providing default values for id and isPrimary for now
    /// This will change when multi-window support is added
    /// - Parameters:
    ///   - id: a unique ID used to identify the window
    ///   - isPrimary: determines if the window is the primary window
    ///   - activeTabId: the ID of the currently selected tab
    ///   - tabData: a list of all tabs associated with the window
    ///   - tabGroupData: the tab groups of the window
    public init(id: UUID,
                activeTabId: UUID,
                tabData: [TabData],
                tabGroupData: [TabGroupData] = []) {
        self.id = id
        self.activeTabId = activeTabId
        self.tabData = tabData
        self.tabGroupData = tabGroupData
    }

    private enum CodingKeys: String, CodingKey {
        case id, activeTabId, tabData, tabGroupData
    }

    /// Windows saved before tab groups have no `tabGroupData`.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        activeTabId = try container.decode(UUID.self, forKey: .activeTabId)
        tabData = try container.decode([TabData].self, forKey: .tabData)
        tabGroupData = try container.decodeIfPresent([TabGroupData].self, forKey: .tabGroupData) ?? []
    }
}
