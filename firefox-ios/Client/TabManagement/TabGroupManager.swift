// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common

@MainActor
protocol TabGroupManaging: AnyObject {
    var groups: [TabGroup] { get }
    var isLoaded: Bool { get }
    var lastPersistenceError: Error? { get }
    var persistedTabIDs: [UUID] { get }

    func restore() async throws
    func groupID(for tabID: TabUUID) -> TabGroupID?
    func activeWindow(for groupID: TabGroupID) -> WindowUUID?
    func tabIDs(in groupID: TabGroupID) -> [TabUUID]
    @discardableResult
    func createGroup(title: String, color: CodableColor, icon: TabGroupIcon) throws -> TabGroupID
    func updateGroup(_ groupID: TabGroupID, title: String, color: CodableColor, icon: TabGroupIcon) throws

    /// Claims `windowUUID` for an empty, inactive group without selecting a tab.
    /// - Returns: The group's host window, so callers can focus it if the group is already open elsewhere.
    @discardableResult
    func openGroup(_ groupID: TabGroupID, in windowUUID: WindowUUID) throws -> WindowUUID

    /// Restores a closed group's tabs once, even when multiple windows request it concurrently.
    func openGroup(_ groupID: TabGroupID,
                   in windowUUID: WindowUUID,
                   restoringTabs: @escaping @MainActor () async throws -> Void) async throws -> WindowUUID

    /// Transfers host ownership for groups containing `tabIDs` to the destination window.
    /// Membership is unchanged; the caller moves the tab records.
    func moveGroupsForWindowMerge(_ tabIDs: Set<TabUUID>, to windowUUID: WindowUUID)

    func closeWindow(_ windowUUID: WindowUUID)
    func deleteGroup(_ groupID: TabGroupID) throws
    func deleteGroup(_ groupID: TabGroupID, removingTabs: ([TabUUID]) async throws -> Void) async throws
    func moveTab(_ tab: Tab, to groupID: TabGroupID?) throws
    func moveTabs(_ tabs: [Tab], to groupID: TabGroupID?) throws
    func registerTab(_ tab: Tab)
    func canRestoreTab(_ tabID: TabUUID, in windowUUID: WindowUUID) -> Bool
    func removeTab(_ tabID: TabUUID)
    func reorderTabs(_ tabIDs: [TabUUID], in windowUUID: WindowUUID)
    func reconcileMembership(with existingTabIDs: Set<TabUUID>)
    func savePendingChanges() async throws
}

extension TabGroupManaging {
    @discardableResult
    func createGroup(title: String, color: CodableColor = TabGroup.defaultColor) throws -> TabGroupID {
        try createGroup(title: title, color: color, icon: TabGroup.defaultIcon)
    }
}

@MainActor
final class TabGroupManager: TabGroupManaging {
    static let didChange = Notification.Name("TabGroupManager.didChange")

    enum GroupError: Error {
        case notLoaded
        case closedWindow
        case unknownGroup
        case invalidTab
        case tabsNotLoaded
        case groupOpenInAnotherWindow
        case groupDeletionInProgress
        case groupOpeningInProgress
    }

    private(set) var groups: [TabGroup] = []
    private(set) var isLoaded = false
    private(set) var lastPersistenceError: Error?

    var persistedTabIDs: [UUID] {
        groups.flatMap(\.tabIDs).compactMap(UUID.init(uuidString:))
    }

    private let storage: any TabGroupStorage
    private let logger: Logger
    private var membership: [TabUUID: TabGroupID] = [:]
    private let registeredTabs = NSHashTable<Tab>(options: [.weakMemory, .objectPointerPersonality])
    private var pendingRemovedTabIDs = Set<TabUUID>()
    private var deletingGroupIDs = Set<TabGroupID>()
    private var activeWindows: [TabGroupID: WindowUUID] = [:]
    private struct GroupOpening {
        let id: UUID
        let window: WindowUUID
        let task: Task<WindowUUID, Error>
    }

    private var openingTasks: [TabGroupID: GroupOpening] = [:]
    private var loadTask: Task<TabGroupSnapshot, Error>?
    private var saveTask: Task<Void, Error>?
    private var pendingSave: TabGroupSnapshot?

    init(storage: any TabGroupStorage, logger: Logger = DefaultLogger.shared) {
        self.storage = storage
        self.logger = logger
    }

    func restore() async throws {
        guard !isLoaded else { return }
        if loadTask == nil {
            let storage = storage
            loadTask = Task { try await storage.load() }
        }
        do {
            guard let loadTask else { return }
            let snapshot = try await loadTask.value
            guard !isLoaded else { return }
            applySnapshot(snapshot)
            isLoaded = true
            self.loadTask = nil
            lastPersistenceError = nil
            for tabID in pendingRemovedTabIDs {
                removeTab(tabID)
            }
            pendingRemovedTabIDs.removeAll()
            NotificationCenter.default.post(name: Self.didChange, object: self)
        } catch {
            loadTask = nil
            lastPersistenceError = error
            logger.log("Could not restore tab groups",
                       level: .fatal,
                       category: .tabs,
                       extra: ["error": error.telemetryDescription])
            throw error
        }
    }

    private func applySnapshot(_ snapshot: TabGroupSnapshot) {
        var groupIDs = Set<TabGroupID>()
        var restoredGroups: [TabGroup] = []
        var restoredMembership: [TabUUID: TabGroupID] = [:]

        // Keep the first occurrence of each group and tab membership in a malformed snapshot.
        for var group in snapshot.groups where !groupIDs.contains(group.id) {
            groupIDs.insert(group.id)
            group.tabIDs = group.tabIDs.filter { tabID in
                guard restoredMembership[tabID] == nil else {
                    return false
                }
                restoredMembership[tabID] = group.id
                return true
            }
            restoredGroups.append(group)
        }

        groups = restoredGroups
        membership = restoredMembership
        updateRegisteredTabs()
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

    @discardableResult
    func createGroup(
        title: String,
        color: CodableColor,
        icon: TabGroupIcon
    ) throws -> TabGroupID {
        guard isLoaded else { throw GroupError.notLoaded }
        let group = TabGroup(title: title, color: color, icon: icon)
        groups.append(group)
        saveChanges()
        return group.id
    }

    func updateGroup(_ groupID: TabGroupID,
                     title: String,
                     color: CodableColor,
                     icon: TabGroupIcon) throws {
        try requireGroup(groupID)
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].title = title
        groups[index].color = color
        groups[index].icon = icon
        saveChanges()
    }

    @discardableResult
    func openGroup(_ groupID: TabGroupID, in windowUUID: WindowUUID) throws -> WindowUUID {
        try requireGroup(groupID)
        if let existing = activeWindows[groupID] { return existing }
        guard tabIDs(in: groupID).isEmpty else { throw GroupError.tabsNotLoaded }
        activeWindows[groupID] = windowUUID
        updateRegisteredTabs()
        return windowUUID
    }

    func openGroup(_ groupID: TabGroupID,
                   in windowUUID: WindowUUID,
                   restoringTabs: @escaping @MainActor () async throws -> Void) async throws -> WindowUUID {
        try requireGroup(groupID)
        if let opening = openingTasks[groupID] {
            do {
                return try await opening.task.value
            } catch GroupError.closedWindow {
                if openingTasks[groupID]?.id == opening.id { openingTasks[groupID] = nil }
                return try await openGroup(groupID, in: windowUUID, restoringTabs: restoringTabs)
            }
        }
        if let host = activeWindows[groupID] { return host }
        let opening = Task { @MainActor in
            try await restoringTabs()
            try requireGroup(groupID)
            if let host = activeWindows[groupID] { return host }
            return try openGroup(groupID, in: windowUUID)
        }
        let openingID = UUID()
        openingTasks[groupID] = GroupOpening(id: openingID, window: windowUUID, task: opening)
        defer {
            if openingTasks[groupID]?.id == openingID { openingTasks[groupID] = nil }
        }
        return try await opening.value
    }

    func moveGroupsForWindowMerge(_ tabIDs: Set<TabUUID>, to windowUUID: WindowUUID) {
        guard isLoaded else { return }
        let movedGroups = Set(tabIDs.compactMap { membership[$0] })
        for groupID in movedGroups {
            activeWindows[groupID] = windowUUID
        }
        updateRegisteredTabs()
    }

    func closeWindow(_ windowUUID: WindowUUID) {
        activeWindows = activeWindows.filter { $0.value != windowUUID }
        updateRegisteredTabs()
    }

    func deleteGroup(_ groupID: TabGroupID) throws {
        guard openingTasks[groupID] == nil else { throw GroupError.groupOpeningInProgress }
        try requireGroup(groupID)
        removeGroupMetadata(groupID)
    }

    func deleteGroup(_ groupID: TabGroupID,
                     removingTabs: ([TabUUID]) async throws -> Void) async throws {
        if let opening = openingTasks[groupID] { _ = try? await opening.task.value }
        try requireGroup(groupID)
        deletingGroupIDs.insert(groupID)
        defer { deletingGroupIDs.remove(groupID) }
        try await removingTabs(tabIDs(in: groupID))
        removeGroupMetadata(groupID)
        try await savePendingChanges()
    }

    private func removeGroupMetadata(_ groupID: TabGroupID) {
        groups.removeAll { $0.id == groupID }
        activeWindows[groupID] = nil
        rebuildMembership()
        saveChanges()
    }

    func moveTab(_ tab: Tab, to groupID: TabGroupID?) throws {
        try moveTabs([tab], to: groupID)
    }

    func moveTabs(_ tabs: [Tab], to groupID: TabGroupID?) throws {
        guard Set(tabs.map(\.windowUUID)).count <= 1 else { throw GroupError.invalidTab }
        for tab in tabs {
            try validateMove(tab, to: groupID)
        }
        var seenIDs = Set<TabUUID>()
        var moving: [Tab] = []
        for tab in tabs where !seenIDs.contains(tab.tabUUID) && membership[tab.tabUUID] != groupID {
            seenIDs.insert(tab.tabUUID)
            moving.append(tab)
        }
        guard !moving.isEmpty else { return }
        let movingIDs = Set(moving.map(\.tabUUID))
        for index in groups.indices {
            groups[index].tabIDs.removeAll { movingIDs.contains($0) }
        }
        if let groupID, let index = groups.firstIndex(where: { $0.id == groupID }) {
            activeWindows[groupID] = moving[0].windowUUID
            for tab in moving {
                groups[index].tabIDs.append(tab.tabUUID)
            }
        }
        rebuildMembership()
        saveChanges()
    }

    private func validateMove(_ tab: Tab, to groupID: TabGroupID?) throws {
        guard isLoaded else { throw GroupError.notLoaded }
        guard !tab.isPrivate, isTabRegistered(tab), UUID(uuidString: tab.tabUUID) != nil else {
            throw GroupError.invalidTab
        }
        if let currentGroup = membership[tab.tabUUID], deletingGroupIDs.contains(currentGroup) {
            throw GroupError.groupDeletionInProgress
        }
        if let currentGroup = membership[tab.tabUUID],
           activeWindows[currentGroup] != tab.windowUUID {
            throw GroupError.invalidTab
        }
        if let groupID {
            try requireGroup(groupID)
            if let window = activeWindows[groupID] {
                guard window == tab.windowUUID else { throw GroupError.groupOpenInAnotherWindow }
            } else if !tabIDs(in: groupID).isEmpty {
                throw GroupError.tabsNotLoaded
            }
        }
    }

    func registerTab(_ tab: Tab) {
        guard isLoaded else { return }
        let isRegistered = isTabRegistered(tab)
        let initialGroupID = isRegistered ? nil : tab.groupID
        if !isRegistered { registeredTabs.add(tab) }
        defer { updateMembership(of: tab) }
        guard !tab.isPrivate else {
            removeTab(tab.tabUUID)
            return
        }
        if let existingGroupID = membership[tab.tabUUID] {
            if activeWindows[existingGroupID] == nil,
               openingTasks[existingGroupID].map({ $0.window == tab.windowUUID }) ?? true {
                activeWindows[existingGroupID] = tab.windowUUID
                updateRegisteredTabs()
                NotificationCenter.default.post(name: Self.didChange, object: self)
            }
        } else if let initialGroupID {
            do {
                try moveTab(tab, to: initialGroupID)
            } catch {
                logger.log("Could not assign tab to group",
                           level: .warning,
                           category: .tabs,
                           extra: ["error": error.telemetryDescription])
            }
        }
    }

    private func isTabRegistered(_ tab: Tab) -> Bool {
        registeredTabs.contains(tab)
    }

    func canRestoreTab(_ tabID: TabUUID, in windowUUID: WindowUUID) -> Bool {
        guard let groupID = membership[tabID] else { return true }
        if let opening = openingTasks[groupID] { return opening.window == windowUUID }
        guard let window = activeWindows[groupID] else { return true }
        return window == windowUUID
    }

    func removeTab(_ tabID: TabUUID) {
        guard isLoaded else {
            pendingRemovedTabIDs.insert(tabID)
            return
        }
        guard membership[tabID] != nil else { return }
        for index in groups.indices {
            groups[index].tabIDs.removeAll { $0 == tabID }
        }
        rebuildMembership()
        saveChanges()
    }

    func reorderTabs(_ tabIDs: [TabUUID], in windowUUID: WindowUUID) {
        guard isLoaded else { return }
        var changed = false
        for index in groups.indices where activeWindows[groups[index].id] == windowUUID {
            let members = Set(groups[index].tabIDs)
            let orderedIDs = tabIDs.filter { members.contains($0) }
            let orderedMembers = Set(orderedIDs)
            let remainingIDs = groups[index].tabIDs.filter { !orderedMembers.contains($0) }
            let reorderedIDs = orderedIDs + remainingIDs
            guard reorderedIDs != groups[index].tabIDs else {
                continue
            }
            groups[index].tabIDs = reorderedIDs
            changed = true
        }
        if changed { saveChanges() }
    }

    /// Call after collecting tab IDs from every live and saved window.
    func reconcileMembership(with existingTabIDs: Set<TabUUID>) {
        guard isLoaded else { return }
        var changed = false
        for index in groups.indices where !deletingGroupIDs.contains(groups[index].id)
            && openingTasks[groups[index].id] == nil {
            let retainedIDs = groups[index].tabIDs.filter { existingTabIDs.contains($0) }
            guard retainedIDs != groups[index].tabIDs else {
                continue
            }
            groups[index].tabIDs = retainedIDs
            changed = true
        }
        guard changed else { return }
        rebuildMembership()
        saveChanges()
    }

    func savePendingChanges() async throws {
        if saveTask == nil, pendingSave != nil { startSaveTask() }
        try await saveTask?.value
    }

    private func requireGroup(_ groupID: TabGroupID) throws {
        guard isLoaded else { throw GroupError.notLoaded }
        guard groups.contains(where: { $0.id == groupID }) else { throw GroupError.unknownGroup }
        guard !deletingGroupIDs.contains(groupID) else { throw GroupError.groupDeletionInProgress }
    }

    private func rebuildMembership() {
        membership = [:]
        for group in groups {
            for tabID in group.tabIDs {
                membership[tabID] = group.id
            }
        }
        updateRegisteredTabs()
    }

    private func updateRegisteredTabs() {
        for tab in registeredTabs.allObjects {
            updateMembership(of: tab)
        }
    }

    private func updateMembership(of tab: Tab) {
        guard !tab.isPrivate, let groupID = membership[tab.tabUUID],
              activeWindows[groupID] == tab.windowUUID else {
            tab.groupID = nil
            return
        }
        tab.groupID = groupID
    }

    private func saveChanges() {
        NotificationCenter.default.post(name: Self.didChange, object: self)
        pendingSave = TabGroupSnapshot(groups: groups)
        if saveTask == nil { startSaveTask() }
    }

    private func startSaveTask() {
        saveTask = Task { [weak self] in
            guard let self else { return }
            while let snapshot = pendingSave {
                pendingSave = nil
                do {
                    try await storage.save(snapshot)
                } catch {
                    pendingSave = pendingSave ?? snapshot
                    lastPersistenceError = error
                    saveTask = nil
                    logger.log("Could not save tab groups: \(error)", level: .warning, category: .tabs)
                    throw error
                }
            }
            lastPersistenceError = nil
            saveTask = nil
        }
    }
}
