// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common

public struct TabDataMoveResult: Sendable {
    public let tabs: [TabData]
    public let cleanupError: Error?

    public init(tabs: [TabData], cleanupError: Error? = nil) {
        self.tabs = tabs
        self.cleanupError = cleanupError
    }
}

public protocol TabDataStore: Sendable {
    /// Fetches the previously saved window data matching the provided UUID,
    /// if it exists. This data contains the list of tabs.
    /// - Returns: The window data object if one was previously saved
    func fetchWindowData(uuid: UUID) async -> WindowData?

    /// Saves the window data (contains the list of tabs) to disk
    /// - Parameter window: the window data object to be saved
    func saveWindowData(window: WindowData, forced: Bool) async

    /// Erases all window data on disk
    func clearAllWindowsData() async

    /// Synchronous function that lists UUIDs for all WindowData currently saved
    /// to disk. Because this requires no decoding (we can just check the list of
    /// saved files in the directory) it is faster than fetchWindowData() and is
    /// preferable when only the UUIDs are needed.
    /// - Returns: a list of UUIDs for any saved WindowData.
    nonisolated func fetchWindowDataUUIDs() -> [WindowUUID]

    /// Reads a consistent inventory across saved windows and backups, or throws if one cannot be read.
    func fetchSavedTabIDs() async throws -> Set<UUID>

    /// Erases the on-disk data for tab windows matching the provided UUIDs.
    /// - Parameter forUUIDs: the UUIDs to delete the on-disk tab files for.
    func removeWindowData(forUUIDs: [WindowUUID]) async

    /// Moves existing tab records into the destination, preserving their IDs and session-store keys.
    func moveTabs(withIDs tabIDs: [UUID], to destination: WindowData) async throws -> TabDataMoveResult

    /// Advances pending-write ownership when live windows are combined.
    @discardableResult
    nonisolated func prepareForWindowMerge(tabIDs: Set<UUID>, to windowUUID: UUID) -> Bool

    /// Removes matching tabs from saved window files and their backups.
    func removeTabs(withIDs tabIDs: Set<UUID>) async throws
}

private final class TabDataWriteCoordinator: @unchecked Sendable {
    static let shared = TabDataWriteCoordinator()
    private let lock = NSLock()
    struct Owner {
        let windowID: UUID
        let tab: TabData
    }

    struct TabWrites {
        var removedIDs = Set<UUID>()
        var owners: [UUID: Owner] = [:]
        var pendingDestinations: [UUID: UUID] = [:]
        var pendingWindowRemovals = Set<UUID>()
        var isLoaded = false
    }

    private var tabWrites: [String: TabWrites] = [:]

    func withLock<T>(for directory: URL, _ operation: (inout TabWrites) throws -> T) rethrows -> T {
        try lock.withLock {
            let path = directory.standardizedFileURL.path
            var writes = tabWrites[path] ?? TabWrites()
            defer { tabWrites[path] = writes }
            return try operation(&writes)
        }
    }
}

public actor DefaultTabDataStore: TabDataStore {
    enum TabDataError: Error {
        case failedToFetchData
    }

    private let logger: Logger
    private let fileManager: TabFileManager
    private let throttleTime: UInt64
    private var windowDataToSave: WindowData?
    private var nextSaveIsScheduled = false
    private let filePrefix = "window-"

    public init(logger: Logger = DefaultLogger.shared,
                fileManager: TabFileManager = DefaultTabFileManager(),
                throttleTime: UInt64 = 2 * NSEC_PER_SEC) {
        self.logger = logger
        self.fileManager = fileManager
        self.throttleTime = throttleTime
    }

    // MARK: Fetching Window Data

    public func fetchWindowData(uuid: UUID) async -> WindowData? {
        guard let window = fetchStoredWindowData(uuid: uuid),
              let directory = fileManager.windowDataDirectory(isBackup: false) else { return nil }
        do {
            return try TabDataWriteCoordinator.shared.withLock(for: directory) { writes in
                try loadOwnershipIfNeeded(&writes)
                return canonicalWindow(window, writes: writes)
            }
        } catch {
            logger.log("Could not resolve saved tab ownership",
                       level: .fatal,
                       category: .tabs,
                       extra: ["error": error.telemetryDescription])
            return nil
        }
    }

    private func fetchStoredWindowData(uuid: UUID) -> WindowData? {
        logger.log("Attempting to fetch window data", level: .debug, category: .tabs)

        // Adding more logging for FXIOS-9517
        var shouldLogFileFailure = false // Whether pulling from the main file failed
        var shouldLogBackupFailure = false // Whether pulling from the backup file failed
        var fileInfoMessage = "" // Specifics of main file failure
        var backupInfoMessage = "" // Specifics of backup file failure
        defer {
            if shouldLogFileFailure {
                let errorMessage: String
                errorMessage = shouldLogBackupFailure
                                ? "Failed to open window data (including backup data)"
                                : "Failed to open window data (but backup recovery worked)"
                logger.log(
                    errorMessage,
                    level: .fatal,
                    category: .tabs,
                    extra: [
                        "windowUUID": uuid.uuidString,
                        "fileInfo": fileInfoMessage,
                        "backupFileInfo": backupInfoMessage
                    ]
                )
            }
        }

        do {
            guard let fileURL = windowURLPath(for: uuid, isBackup: false) else {
                fileInfoMessage += "fileURL nil"
                shouldLogFileFailure = true
                throw TabDataError.failedToFetchData
            }

            guard fileManager.fileExists(atPath: fileURL) else {
                fileInfoMessage += "file doesn't exist"
                shouldLogFileFailure = true
                throw TabDataError.failedToFetchData
            }

            guard let windowData = parseWindowDataFile(fromURL: fileURL) else {
                fileInfoMessage += "file parsing failed"
                shouldLogFileFailure = true
                throw TabDataError.failedToFetchData
            }

            logger.log("Successfully fetched window data", level: .debug, category: .tabs)
            return windowData
        } catch {
            logger.log("Error fetching window data for UUID: \(uuid) Error: \(error)", level: .warning, category: .tabs)

            guard let backupURL = windowURLPath(for: uuid, isBackup: true) else {
                backupInfoMessage += "backup fileURL nil"
                shouldLogBackupFailure = true
                return nil
            }

            guard fileManager.fileExists(atPath: backupURL) else {
                backupInfoMessage += "backup file doesn't exist"
                shouldLogBackupFailure = true
                return nil
            }

            guard let backupWindowData = parseWindowDataFile(fromURL: backupURL) else {
                backupInfoMessage += "backup file parsing failed"
                shouldLogBackupFailure = true
                return nil
            }

            logger.log("Returned backup window data for UUID: \(uuid)", level: .debug, category: .tabs)
            return backupWindowData
        }
    }

    nonisolated public func fetchWindowDataUUIDs() -> [WindowUUID] {
        guard let directoryURL = fileManager.windowDataDirectory(isBackup: false) else {
            logger.log("Could not resolve window data directory", level: .warning, category: .tabs)
            return []
        }

        let fileURLs = fileManager.contentsOfDirectory(at: directoryURL)

        return fileURLs.compactMap { windowUUID(fromURL: $0) }
    }

    public func fetchSavedTabIDs() async throws -> Set<UUID> {
        guard let primaryDirectory = fileManager.windowDataDirectory(isBackup: false),
              let backupDirectory = fileManager.windowDataDirectory(isBackup: true) else {
            throw TabDataError.failedToFetchData
        }
        return try TabDataWriteCoordinator.shared.withLock(for: primaryDirectory) { _ in
            Set(try savedWindows(in: [primaryDirectory, backupDirectory]).flatMap { $0.window.tabData.map(\.id) })
        }
    }

    private func parseWindowDataFile(fromURL url: URL) -> WindowData? {
        return try? fileManager.getWindowDataFromPath(path: url)
    }

    // MARK: - Saving Data

    public func saveWindowData(window: WindowData, forced: Bool) async {
        guard let windowSavingPath = windowURLPath(for: window.id, isBackup: false) else {
            logger.log("Not saving window data. Could not build window saving path.",
                       level: .warning,
                       category: .tabs)
            return
        }

        // Hold onto a copy of the latest window data so whenever the save happens it is using the latest
        windowDataToSave = window

        if let windowDataDirectoryURL = fileManager.windowDataDirectory(isBackup: false),
           !fileManager.fileExists(atPath: windowDataDirectoryURL) {
            fileManager.createDirectoryAtPath(path: windowDataDirectoryURL)
        }

        logger.log("Save window data, is forced: \(forced)",
                   level: .debug,
                   category: .tabs)
        let directory = windowSavingPath.deletingLastPathComponent()
        let commitsMove = TabDataWriteCoordinator.shared.withLock(for: directory) { writes in
            window.tabData.contains { writes.pendingDestinations[$0.id] == window.id }
        }
        if forced || commitsMove {
            await writeWindowDataToFile(path: windowSavingPath)
        } else {
            await writeWindowDataToFileWithThrottle(path: windowSavingPath)
        }
    }

    private func createWindowDataBackup(windowPath: URL, excluding tabIDs: Set<UUID>) {
        guard let windowID = windowDataToSave?.id else {
            logger.log("Failed to create window data backup. Window to save is nil",
                       level: .warning,
                       category: .tabs)
            return
        }

        guard let backupWindowSavingPath = windowURLPath(for: windowID, isBackup: true) else {
            logger.log("Failed to create window data backup. Could not create windowURLPath.",
                       level: .warning,
                       category: .tabs)
            return
        }

        guard let backupDirectoryPath = fileManager.windowDataDirectory(isBackup: true) else {
            logger.log("Failed to create window data backup. No backup directory path.",
                       level: .warning,
                       category: .tabs)
            return
        }

        if !fileManager.fileExists(atPath: backupDirectoryPath) {
            fileManager.createDirectoryAtPath(path: backupDirectoryPath)
        }
        do {
            if tabIDs.isEmpty {
                try fileManager.copyItem(at: windowPath, to: backupWindowSavingPath)
            } else {
                guard let window = try fileManager.getWindowDataFromPath(path: windowPath) else {
                    throw TabDataError.failedToFetchData
                }
                let filtered = removingTabs(tabIDs, from: window)
                if filtered.tabData.count == window.tabData.count {
                    try fileManager.copyItem(at: windowPath, to: backupWindowSavingPath)
                } else {
                    try fileManager.writeWindowData(windowData: filtered, to: backupWindowSavingPath)
                }
            }
        } catch {
            logger.log("Failed to create window data backup: \(error)",
                       level: .warning,
                       category: .tabs)
        }
    }

    // Throttles the saving of the data so that it happens every 'throttleTime' nanoseconds
    // as long as their is new data to be saved
    private func writeWindowDataToFileWithThrottle(path: URL) async {
        // Ignore the request because a save is already scheduled to happen
        guard !nextSaveIsScheduled else { return }

        // Set the guard bool to true so no new saves can be initiated while waiting
        nextSaveIsScheduled = true

        // Dispatch to a task so as not to block the caller
        Task {
            // Once the throttle time has passed initiate the save and reset the bool
            try? await Task.sleep(nanoseconds: throttleTime)
            nextSaveIsScheduled = false
            await writeWindowDataToFile(path: path, createBackup: true)
        }
    }

    private func writeWindowDataToFile(path: URL, createBackup: Bool = false) async {
        do {
            guard let windowDataToSave = windowDataToSave else {
                logger.log("Tried to save window data but found nil",
                           level: .fatal,
                           category: .tabs)
                return
            }
            try TabDataWriteCoordinator.shared.withLock(for: path.deletingLastPathComponent()) { writes in
                try loadOwnershipIfNeeded(&writes)
                let prepared = try prepareWindowForSaving(windowDataToSave, writes: writes, primaryURL: path)
                let window = prepared.window
                if window.tabData.contains(where: { writes.pendingDestinations[$0.id] == window.id }) {
                    guard let backupURL = windowURLPath(for: window.id, isBackup: true) else {
                        throw TabDataError.failedToFetchData
                    }
                    try writeMovedWindow(window, to: path, backupURL: backupURL)
                } else {
                    let excludedIDs = writes.removedIDs.union(prepared.removedIDs)
                        .union(staleTabIDs(in: window, writes: writes))
                    if createBackup, fileManager.fileExists(atPath: path) {
                        createWindowDataBackup(windowPath: path, excluding: excludedIDs)
                    }
                    try fileManager.writeWindowData(windowData: window, to: path)
                }
                recordCommittedWindow(window, removedIDs: prepared.removedIDs, writes: &writes)
                finishPendingWindowRemovals(writes: &writes)
            }
        } catch {
            logger.log("Failed to save window data: \(error)",
                       level: .warning,
                       category: .tabs)
        }
    }

    // MARK: - Moving Tab Data

    public func moveTabs(withIDs tabIDs: [UUID], to destination: WindowData) async throws -> TabDataMoveResult {
        guard !tabIDs.isEmpty else { return TabDataMoveResult(tabs: []) }
        guard let primaryDirectory = fileManager.windowDataDirectory(isBackup: false),
              let backupDirectory = fileManager.windowDataDirectory(isBackup: true),
              let destinationURL = windowURLPath(for: destination.id, isBackup: false),
              let destinationBackupURL = windowURLPath(for: destination.id, isBackup: true) else {
            throw TabDataError.failedToFetchData
        }

        return try TabDataWriteCoordinator.shared.withLock(for: primaryDirectory) { writes in
            try Task.checkCancellation()
            let requestedIDs = Set(tabIDs)
            guard requestedIDs.isDisjoint(with: writes.removedIDs) else { throw TabDataError.failedToFetchData }
            let savedWindows = try savedWindows(in: [primaryDirectory, backupDirectory])
            try loadOwnershipIfNeeded(&writes)
            let preferred = preferredWindows(from: savedWindows, primaryDirectory: primaryDirectory)
            let records = try recordOwners(in: preferred, requiringUnique: requestedIDs)
            let tabs = try tabIDs.compactMap { id -> TabData? in
                guard let record = records[id] else { return nil }
                let generation = record.tab.moveGeneration ?? 0
                guard generation < UInt64.max else { throw TabDataError.failedToFetchData }
                let next = generation > 0 && record.windowID == destination.id ? generation : generation + 1
                return record.tab.withMoveGeneration(next)
            }
            guard tabs.count == tabIDs.count, tabs.allSatisfy({ !$0.isPrivate }) else {
                throw TabDataError.failedToFetchData
            }
            let prepared = try prepareWindowForSaving(destination,
                                                      writes: writes,
                                                      primaryURL: destinationURL,
                                                      preserving: requestedIDs)
            let updated = WindowData(id: destination.id,
                                     activeTabId: destination.activeTabId,
                                     tabData: prepared.window.tabData.filter { !requestedIDs.contains($0.id) } + tabs)
            try writeMovedWindow(updated, to: destinationURL, backupURL: destinationBackupURL)
            windowDataToSave = updated
            recordCommittedWindow(updated, removedIDs: prepared.removedIDs, writes: &writes)
            let cleanupError = removeMovedTabs(requestedIDs.union(writes.removedIDs), from: savedWindows, excluding: destination.id)
            finishPendingWindowRemovals(writes: &writes)
            return TabDataMoveResult(tabs: tabs, cleanupError: cleanupError)
        }
    }

    @discardableResult
    nonisolated public func prepareForWindowMerge(tabIDs: Set<UUID>, to windowUUID: UUID) -> Bool {
        guard let directory = fileManager.windowDataDirectory(isBackup: false) else { return false }
        return TabDataWriteCoordinator.shared.withLock(for: directory) { writes in
            let pendingIDs = writes.isLoaded ? Set(tabIDs.filter { writes.owners[$0] != nil }) : tabIDs
            for tabID in pendingIDs { writes.pendingDestinations[tabID] = windowUUID }
            return !pendingIDs.isEmpty
        }
    }

    private func removeMovedTabs(_ tabIDs: Set<UUID>,
                                 from windows: [(window: WindowData, url: URL)],
                                 excluding destinationID: UUID) -> Error? {
        var cleanupError: Error?
        for saved in windows where saved.window.id != destinationID {
            let filtered = removingTabs(tabIDs, from: saved.window)
            guard filtered.tabData.count != saved.window.tabData.count else { continue }
            do {
                try fileManager.writeWindowData(windowData: filtered, to: saved.url)
            } catch {
                cleanupError = error
            }
        }
        return cleanupError
    }

    private func writeMovedWindow(_ window: WindowData, to url: URL, backupURL: URL) throws {
        for path in [backupURL, url] {
            let directory = path.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: directory) { fileManager.createDirectoryAtPath(path: directory) }
            try fileManager.writeWindowData(windowData: window, to: path)
        }
    }

    private func savedWindows(in directories: [URL]) throws -> [(window: WindowData, url: URL)] {
        let files = directories.flatMap { fileManager.contentsOfDirectory(at: $0) }
        return try files.compactMap { url in
            guard windowUUID(fromURL: url) != nil else { return nil }
            guard let window = try fileManager.getWindowDataFromPath(path: url) else {
                throw TabDataError.failedToFetchData
            }
            return (window, url)
        }
    }

    private func loadOwnershipIfNeeded(_ writes: inout TabDataWriteCoordinator.TabWrites) throws {
        guard !writes.isLoaded else { return }
        guard let primary = fileManager.windowDataDirectory(isBackup: false) else { throw TabDataError.failedToFetchData }
        let backup = fileManager.windowDataDirectory(isBackup: true)
        let primaryFiles = fileManager.contentsOfDirectory(at: primary)
        let backupFiles = backup.map { fileManager.contentsOfDirectory(at: $0) } ?? []
        let windowIDs = Set((primaryFiles + backupFiles).compactMap { windowUUID(fromURL: $0) })
        var hasUnreadableWindow = false
        let windows = windowIDs.compactMap { id -> WindowData? in
            let primaryURL = primary.appendingPathComponent(filePrefix + id.uuidString)
            let backupURL = backup?.appendingPathComponent(filePrefix + id.uuidString)
            let window = primaryFiles.contains(primaryURL) ? try? fileManager.getWindowDataFromPath(path: primaryURL) : nil
            let recovery: WindowData?
            if let backupURL, backupFiles.contains(backupURL) {
                recovery = try? fileManager.getWindowDataFromPath(path: backupURL)
            } else {
                recovery = nil
            }
            guard let recovered = window ?? recovery else {
                hasUnreadableWindow = true
                logger.log("Could not inspect saved window for moved tab records",
                           level: .fatal,
                           category: .tabs,
                           extra: ["windowUUID": id.uuidString])
                return nil
            }
            return recovered
        }
        writes.owners = try recordOwners(in: windows).filter { ($0.value.tab.moveGeneration ?? 0) > 0 }
        writes.isLoaded = !hasUnreadableWindow
    }

    private func preferredWindows(from saved: [(window: WindowData, url: URL)],
                                  primaryDirectory: URL) -> [WindowData] {
        let primaryPath = primaryDirectory.standardizedFileURL.path
        var windows: [UUID: WindowData] = [:]
        for record in saved where windows[record.window.id] == nil
            || record.url.deletingLastPathComponent().standardizedFileURL.path == primaryPath {
            windows[record.window.id] = record.window
        }
        return Array(windows.values)
    }

    private func recordOwners(in windows: [WindowData],
                              requiringUnique tabIDs: Set<UUID> = []) throws -> [UUID: TabDataWriteCoordinator.Owner] {
        var owners: [UUID: TabDataWriteCoordinator.Owner] = [:]
        let records = windows.flatMap { window in window.tabData.map { (window.id, $0) } }
        for (windowID, tab) in records {
            let generation = tab.moveGeneration ?? 0
            let shouldReplace: Bool
            if let previous = owners[tab.id] {
                let previousGeneration = previous.tab.moveGeneration ?? 0
                if generation == previousGeneration, previous.tab != tab,
                   generation > 0 || tabIDs.contains(tab.id) { throw TabDataError.failedToFetchData }
                shouldReplace = generation > previousGeneration
                    || (generation == previousGeneration && windowID.uuidString < previous.windowID.uuidString)
            } else {
                shouldReplace = true
            }
            if shouldReplace { owners[tab.id] = TabDataWriteCoordinator.Owner(windowID: windowID, tab: tab) }
        }
        return owners
    }

    private func staleTabIDs(in window: WindowData, writes: TabDataWriteCoordinator.TabWrites) -> Set<UUID> {
        Set(writes.owners.compactMap { $0.value.windowID == window.id ? nil : $0.key })
    }

    private func canonicalWindow(_ window: WindowData, writes: TabDataWriteCoordinator.TabWrites) -> WindowData {
        let filtered = removingTabs(writes.removedIDs.union(staleTabIDs(in: window, writes: writes)), from: window)
        let tabs = filtered.tabData.map { writes.owners[$0.id]?.tab ?? $0 }
        return WindowData(id: window.id, activeTabId: filtered.activeTabId, tabData: tabs)
    }

    private func prepareWindowForSaving(_ incoming: WindowData,
                                        writes: TabDataWriteCoordinator.TabWrites,
                                        primaryURL: URL,
                                        preserving tabIDs: Set<UUID> = []
    ) throws -> (window: WindowData, removedIDs: Set<UUID>) {
        let incomingIDs = Set(incoming.tabData.map(\.id))
        var removedIDs = Set(writes.owners.compactMap { id, owner -> UUID? in
            guard !incomingIDs.contains(id), !tabIDs.contains(id) else { return nil }
            return owner.windowID == incoming.id && writes.pendingDestinations[id] == nil ? id : nil
        })
        var retainedIDs = Set<UUID>()
        if !removedIDs.isEmpty {
            do {
                try removeTabCopies(removedIDs, excluding: primaryURL)
            } catch {
                logger.log("Could not remove stale tab copies; retaining their canonical records",
                           level: .warning,
                           category: .tabs,
                           extra: ["error": error.telemetryDescription])
                retainedIDs.formUnion(removedIDs)
                removedIDs.removeAll()
            }
        }
        var tabs = try incoming.tabData.compactMap { tab -> TabData? in
            guard !writes.removedIDs.contains(tab.id) else { return nil }
            guard let owner = writes.owners[tab.id] else { return tab }
            if owner.windowID == incoming.id { return tab.withMoveGeneration(owner.tab.moveGeneration ?? 0) }
            guard writes.pendingDestinations[tab.id] == incoming.id else { return nil }
            guard let generation = owner.tab.moveGeneration, generation < UInt64.max else {
                throw TabDataError.failedToFetchData
            }
            return tab.withMoveGeneration(generation + 1)
        }
        retainedIDs.formUnion(writes.owners.compactMap { id, owner -> UUID? in
            owner.windowID == incoming.id && writes.pendingDestinations[id] != nil && !incomingIDs.contains(id) ? id : nil
        })
        if !retainedIDs.isEmpty {
            guard let original = fetchStoredWindowData(uuid: incoming.id) else { throw TabDataError.failedToFetchData }
            let retained = original.tabData.filter { retainedIDs.contains($0.id) }
            guard retained.count == retainedIDs.count else { throw TabDataError.failedToFetchData }
            tabs.append(contentsOf: retained.map { writes.owners[$0.id]?.tab ?? $0 })
        }
        let filteredIDs = incomingIDs.subtracting(tabs.map(\.id))
        let survivingActiveID = tabs.first?.id ?? incoming.activeTabId
        let activeID = filteredIDs.contains(incoming.activeTabId) ? survivingActiveID : incoming.activeTabId
        return (WindowData(id: incoming.id, activeTabId: activeID, tabData: tabs), removedIDs)
    }

    private func removeTabCopies(_ tabIDs: Set<UUID>, excluding primaryURL: URL) throws {
        guard let primary = fileManager.windowDataDirectory(isBackup: false),
              let backup = fileManager.windowDataDirectory(isBackup: true) else { throw TabDataError.failedToFetchData }
        for saved in try savedWindows(in: [primary, backup]) where saved.url != primaryURL {
            let filtered = removingTabs(tabIDs, from: saved.window)
            if filtered.tabData.count != saved.window.tabData.count {
                try fileManager.writeWindowData(windowData: filtered, to: saved.url)
            }
        }
    }

    private func recordCommittedWindow(_ window: WindowData,
                                       removedIDs: Set<UUID>,
                                       writes: inout TabDataWriteCoordinator.TabWrites) {
        for tab in window.tabData {
            if (tab.moveGeneration ?? 0) > 0 {
                writes.owners[tab.id] = TabDataWriteCoordinator.Owner(windowID: window.id, tab: tab)
            }
            if writes.pendingDestinations[tab.id] == window.id { writes.pendingDestinations[tab.id] = nil }
        }
        writes.removedIDs.formUnion(removedIDs)
        for id in removedIDs {
            writes.owners[id] = nil
            writes.pendingDestinations[id] = nil
        }
    }

    private func hasPendingMove(from windowID: UUID, writes: TabDataWriteCoordinator.TabWrites) -> Bool {
        writes.owners.contains { $0.value.windowID == windowID && writes.pendingDestinations[$0.key] != nil }
    }

    private func finishPendingWindowRemovals(writes: inout TabDataWriteCoordinator.TabWrites) {
        for id in writes.pendingWindowRemovals where !hasPendingMove(from: id, writes: writes) {
            if let url = windowURLPath(for: id, isBackup: false) { fileManager.removeFileAt(path: url) }
            writes.pendingWindowRemovals.remove(id)
        }
    }

    // MARK: - Deleting Window Data

    public func removeTabs(withIDs tabIDs: Set<UUID>) async throws {
        guard !tabIDs.isEmpty else { return }
        guard let primaryDirectory = fileManager.windowDataDirectory(isBackup: false),
              let backupDirectory = fileManager.windowDataDirectory(isBackup: true) else {
            throw TabDataError.failedToFetchData
        }

        try TabDataWriteCoordinator.shared.withLock(for: primaryDirectory) { writes in
            try removeTabRecords(tabIDs, primary: primaryDirectory, backup: backupDirectory, writes: &writes)
        }
    }

    private func removeTabRecords(_ tabIDs: Set<UUID>,
                                  primary: URL,
                                  backup: URL,
                                  writes: inout TabDataWriteCoordinator.TabWrites) throws {
        let saved = try savedWindows(in: [primary, backup])
        if !writes.isLoaded {
            let preferred = preferredWindows(from: saved, primaryDirectory: primary)
            writes.owners = try recordOwners(in: preferred).filter { ($0.value.tab.moveGeneration ?? 0) > 0 }
            writes.isLoaded = true
        }
        let primaryPath = primary.standardizedFileURL.path
        let primaryIDs = Set(saved.filter {
            $0.url.deletingLastPathComponent().standardizedFileURL.path == primaryPath
        }.map { $0.window.id })
        var cleanupUpdates: [(window: WindowData, url: URL)] = []
        var canonicalUpdates: [(window: WindowData, url: URL)] = []
        for record in saved {
            let isPrimary = record.url.deletingLastPathComponent().standardizedFileURL.path == primaryPath
            let isCanonicalFile = isPrimary || !primaryIDs.contains(record.window.id)
            let canonicalIDs = isCanonicalFile ? Set(record.window.tabData.compactMap { tab -> UUID? in
                writes.owners[tab.id]?.windowID == record.window.id && tabIDs.contains(tab.id) ? tab.id : nil
            }) : []
            let cleaned = removingTabs(tabIDs.subtracting(canonicalIDs), from: record.window)
            if cleaned.tabData.count != record.window.tabData.count { cleanupUpdates.append((cleaned, record.url)) }
            let removed = removingTabs(canonicalIDs, from: cleaned)
            if removed.tabData.count != cleaned.tabData.count { canonicalUpdates.append((removed, record.url)) }
        }
        for update in cleanupUpdates + canonicalUpdates {
            try fileManager.writeWindowData(windowData: update.window, to: update.url)
        }
        writes.removedIDs.formUnion(tabIDs)
        for tabID in tabIDs {
            writes.owners[tabID] = nil
            writes.pendingDestinations[tabID] = nil
        }
        finishPendingWindowRemovals(writes: &writes)
    }

    private func removingTabs(_ tabIDs: Set<UUID>, from window: WindowData) -> WindowData {
        guard !tabIDs.isEmpty else { return window }
        let tabs = window.tabData.filter { !tabIDs.contains($0.id) }
        guard tabs.count != window.tabData.count else { return window }
        let activeTabID = tabIDs.contains(window.activeTabId)
            ? tabs.first?.id ?? window.activeTabId : window.activeTabId
        return WindowData(id: window.id, activeTabId: activeTabID, tabData: tabs)
    }

    public func clearAllWindowsData() async {
        guard let directoryURL = fileManager.windowDataDirectory(isBackup: false),
              let backupURL = fileManager.windowDataDirectory(isBackup: true) else {
            return
        }
        TabDataWriteCoordinator.shared.withLock(for: directoryURL) { writes in
            fileManager.removeAllFilesAt(directory: directoryURL)
            fileManager.removeAllFilesAt(directory: backupURL)
            writes = TabDataWriteCoordinator.TabWrites()
        }
    }

    public func removeWindowData(forUUIDs uuids: [WindowUUID]) async {
        guard let directoryURL = fileManager.windowDataDirectory(isBackup: false) else { return }

        TabDataWriteCoordinator.shared.withLock(for: directoryURL) { writes in
            if !writes.isLoaded, !writes.pendingDestinations.isEmpty {
                do {
                    try loadOwnershipIfNeeded(&writes)
                } catch {
                    logger.log("Could not resolve pending tab transfers before removing a window",
                               level: .warning,
                               category: .tabs,
                               extra: ["error": error.telemetryDescription])
                    return
                }
            }
            let fileURLs = fileManager.contentsOfDirectory(at: directoryURL)

            for url in fileURLs {
                guard let uuid = windowUUID(fromURL: url) else { continue }
                guard uuids.contains(where: { $0 == uuid }) else {
                    logger.log("Will not remove window data for UUID: \(uuid)", level: .info, category: .tabs)
                    continue
                }
                if hasPendingMove(from: uuid, writes: writes) {
                    writes.pendingWindowRemovals.insert(uuid)
                } else {
                    logger.log("Removing window data for UUID: \(uuid)", level: .info, category: .tabs)
                    fileManager.removeFileAt(path: url)
                }
            }
        }
    }

    // MARK: - URL Utils

    private func windowURLPath(for windowID: UUID, isBackup: Bool) -> URL? {
        guard let baseURL = fileManager.windowDataDirectory(isBackup: isBackup) else { return nil }
        let baseFilePath = filePrefix + windowID.uuidString
        return baseURL.appendingPathComponent(baseFilePath)
    }

    /// For a URL that points to a window tab data file, returns the associated UUID
    /// for that window based on the file name.
    /// - Parameter url: the URL to parse.
    /// - Returns: a window UUID or nil if the URL was invalid.
    nonisolated private func windowUUID(fromURL url: URL) -> WindowUUID? {
        let file = url.lastPathComponent
        guard file.hasPrefix(filePrefix) else { return nil }
        let uuidString = String(file.dropFirst(filePrefix.count))
        return WindowUUID(uuidString: uuidString)
    }
}
