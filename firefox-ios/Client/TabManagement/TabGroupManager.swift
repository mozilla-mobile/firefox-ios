// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import TabDataStore

/// Owns one window's tab groups. Membership lives on each tab's `groupID`, and the groups are
/// saved with the window's tabs in its `WindowData`.
@MainActor
protocol TabGroupManaging: AnyObject {
    var groups: [TabGroup] { get }
    /// Whether the window's saved groups were loaded. Groups cannot change before then.
    var isLoaded: Bool { get }
    /// Called after the groups change, so the window can save them.
    var onChange: (() -> Void)? { get set }

    /// Replaces the groups with the window's saved groups.
    func load(_ savedGroups: [TabGroupData])
    func group(withID groupID: TabGroupID) -> TabGroup?
    @discardableResult
    func createGroup(title: String, color: CodableColor, icon: TabGroupIcon) throws -> TabGroupID
    func updateGroup(_ groupID: TabGroupID, title: String, color: CodableColor, icon: TabGroupIcon) throws
    func deleteGroup(_ groupID: TabGroupID) throws
}

extension TabGroupManaging {
    @discardableResult
    func createGroup(title: String, color: CodableColor = TabGroup.defaultColor) throws -> TabGroupID {
        try createGroup(title: title, color: color, icon: TabGroup.defaultIcon)
    }

    func containsGroup(_ groupID: TabGroupID) -> Bool {
        group(withID: groupID) != nil
    }
}

@MainActor
final class TabGroupManager: TabGroupManaging {
    /// Posted with the manager as the object when its groups or its window's group membership change.
    static let didChange = Notification.Name("TabGroupManager.didChange")

    enum GroupError: Error {
        case notLoaded
        case unknownGroup
    }

    private(set) var groups: [TabGroup] = []
    private(set) var isLoaded = false
    var onChange: (() -> Void)?

    func load(_ savedGroups: [TabGroupData]) {
        groups = uniqueGroups(in: savedGroups.map(TabGroup.init(data:)))
        isLoaded = true
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    func group(withID groupID: TabGroupID) -> TabGroup? {
        groups.first { $0.id == groupID }
    }

    @discardableResult
    func createGroup(title: String, color: CodableColor, icon: TabGroupIcon) throws -> TabGroupID {
        guard isLoaded else { throw GroupError.notLoaded }
        let group = TabGroup(title: title, color: color, icon: icon)
        groups.append(group)
        changed()
        return group.id
    }

    func updateGroup(_ groupID: TabGroupID, title: String, color: CodableColor, icon: TabGroupIcon) throws {
        let index = try requireGroupIndex(groupID)
        groups[index].title = title
        groups[index].color = color
        groups[index].icon = icon
        changed()
    }

    func deleteGroup(_ groupID: TabGroupID) throws {
        let index = try requireGroupIndex(groupID)
        groups.remove(at: index)
        changed()
    }

    private func changed() {
        NotificationCenter.default.post(name: Self.didChange, object: self)
        onChange?()
    }

    /// Keeps the first occurrence of each group ID in malformed saved data.
    private func uniqueGroups(in savedGroups: [TabGroup]) -> [TabGroup] {
        var seenIDs = Set<TabGroupID>()
        return savedGroups.filter { seenIDs.insert($0.id).inserted }
    }

    private func requireGroupIndex(_ groupID: TabGroupID) throws -> Int {
        guard isLoaded else { throw GroupError.notLoaded }
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { throw GroupError.unknownGroup }
        return index
    }
}
