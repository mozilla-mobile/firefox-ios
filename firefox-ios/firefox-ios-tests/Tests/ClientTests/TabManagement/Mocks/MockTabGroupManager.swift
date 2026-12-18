// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common
import TabDataStore
@testable import Client

@MainActor
final class MockTabGroupManager: TabGroupManaging {
    var groups: [TabGroup] = []
    var isLoaded = false
    var onChange: (() -> Void)?
    var createdGroupID = UUID()
    var loadedGroups: [[TabGroupData]] = []
    var deletedGroupIDs: [TabGroupID] = []

    func load(_ savedGroups: [TabGroupData]) {
        loadedGroups.append(savedGroups)
        groups = savedGroups.map(TabGroup.init(data:))
        isLoaded = true
    }

    func group(withID groupID: TabGroupID) -> TabGroup? {
        groups.first { $0.id == groupID }
    }

    func createGroup(title: String, color: CodableColor, icon: TabGroupIcon) throws -> TabGroupID {
        groups.append(TabGroup(id: createdGroupID, title: title, color: color, icon: icon))
        return createdGroupID
    }

    func updateGroup(_ groupID: TabGroupID, title: String, color: CodableColor, icon: TabGroupIcon) throws {}

    func deleteGroup(_ groupID: TabGroupID) throws {
        deletedGroupIDs.append(groupID)
        groups.removeAll { $0.id == groupID }
    }
}
