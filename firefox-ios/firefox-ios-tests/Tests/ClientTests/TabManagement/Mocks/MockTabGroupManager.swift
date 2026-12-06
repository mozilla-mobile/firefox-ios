// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common
@testable import Client

@MainActor
final class MockTabGroupManager: TabGroupManaging {
    var groups: [TabGroup] = []
    var isLoaded = false
    var lastPersistenceError: Error?
    var membership: [TabUUID: TabGroupID] = [:]
    var activeWindows: [TabGroupID: WindowUUID] = [:]
    var createdGroupID = UUID()
    var canRestoreTabResult = true
    var restoreCalled = 0
    var savePendingChangesCalled = 0
    var registeredTabIDs: [TabUUID] = []
    var removedTabIDs: [TabUUID] = []
    var reconciledTabIDs: [Set<TabUUID>] = []

    var persistedTabIDs: [UUID] {
        groups.flatMap(\.tabIDs).compactMap(UUID.init(uuidString:))
    }

    func restore() async throws {
        restoreCalled += 1
    }

    func groupID(for tabID: TabUUID) -> TabGroupID? {
        membership[tabID]
    }

    func activeWindow(for groupID: TabGroupID) -> WindowUUID? {
        activeWindows[groupID]
    }

    func tabIDs(in groupID: TabGroupID) -> [TabUUID] {
        groups.first(where: { $0.id == groupID })?.tabIDs ?? []
    }

    func createGroup(title: String, color: CodableColor, icon: TabGroupIcon) throws -> TabGroupID {
        createdGroupID
    }

    func updateGroup(_ groupID: TabGroupID, title: String, color: CodableColor, icon: TabGroupIcon) throws {}

    func openGroup(_ groupID: TabGroupID, in windowUUID: WindowUUID) throws -> WindowUUID {
        activeWindows[groupID] ?? windowUUID
    }

    func openGroup(_ groupID: TabGroupID,
                   in windowUUID: WindowUUID,
                   restoringTabs: @escaping @MainActor () async throws -> Void) async throws -> WindowUUID {
        if let host = activeWindows[groupID] { return host }
        try await restoringTabs()
        return try openGroup(groupID, in: windowUUID)
    }

    func moveGroupsForWindowMerge(_ tabIDs: Set<TabUUID>, to windowUUID: WindowUUID) {}

    func closeWindow(_ windowUUID: WindowUUID) {}

    func deleteGroup(_ groupID: TabGroupID) throws {}

    func deleteGroup(_ groupID: TabGroupID,
                     removingTabs: ([TabUUID]) async throws -> Void) async throws {
        try await removingTabs(tabIDs(in: groupID))
        try deleteGroup(groupID)
        try await savePendingChanges()
    }

    func moveTab(_ tab: Tab, to groupID: TabGroupID?) throws {}

    func moveTabs(_ tabs: [Tab], to groupID: TabGroupID?) throws {}

    func registerTab(_ tab: Tab) {
        registeredTabIDs.append(tab.tabUUID)
    }

    func canRestoreTab(_ tabID: TabUUID, in windowUUID: WindowUUID) -> Bool {
        canRestoreTabResult
    }

    func removeTab(_ tabID: TabUUID) {
        removedTabIDs.append(tabID)
    }

    func reorderTabs(_ tabIDs: [TabUUID], in windowUUID: WindowUUID) {}

    func reconcileMembership(with existingTabIDs: Set<TabUUID>) {
        reconciledTabIDs.append(existingTabIDs)
    }

    func savePendingChanges() async throws {
        savePendingChangesCalled += 1
    }
}
