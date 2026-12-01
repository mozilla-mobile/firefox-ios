// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import TabDataStore
import Common
import XCTest

final class MockTabDataStore: TabDataStore, @unchecked Sendable {
    var fetchWindowDataCalledCount = 0
    var suspendFetch = false
    var onFetch: (@Sendable () -> Void)?
    private var fetchContinuation: CheckedContinuation<WindowData?, Never>?
    private var pendingFetchWindowUUID: UUID?
    var saveWindowDataCalledCount = 0
    var saveWindowDataForcedValue = false
    var fetchTabWindowData: WindowData?
    var windowDataByUUID: [UUID: WindowData] = [:]
    var unreadableWindowUUIDs = Set<UUID>()
    var saveWindowData: WindowData?
    var onSave: (@Sendable (WindowData) -> Void)?
    var clearAllWindowsDataCalled = 0
    var removeWindowDataCalled = 0
    var removeTabsError: Error?
    var removedTabIDs = Set<UUID>()
    var removeTabsCalledCount = 0
    var suspendRemoveTabs = false
    var onRemoveTabs: (@Sendable () -> Void)?
    private var removeTabsContinuation: CheckedContinuation<Void, Never>?
    var removedWindowDataUUIDs: [WindowUUID] = []
    private var persistedTabWindowUUIDs: [UUID] = []

    func fetchWindowDataUUIDs() -> [UUID] {
        return persistedTabWindowUUIDs
    }

    func fetchWindowData(uuid: UUID) async -> WindowData? {
        fetchWindowDataCalledCount += 1
        if suspendFetch {
            pendingFetchWindowUUID = uuid
            return await withCheckedContinuation {
                fetchContinuation = $0
                onFetch?()
            }
        }
        return windowData(for: uuid)
    }

    func resumeFetch() {
        let result = pendingFetchWindowUUID.flatMap { windowData(for: $0) }
        fetchContinuation?.resume(returning: result)
        fetchContinuation = nil
        pendingFetchWindowUUID = nil
        suspendFetch = false
    }

    func saveWindowData(window: WindowData, forced: Bool) async {
        saveWindowDataCalledCount += 1
        saveWindowDataForcedValue = forced
        saveWindowData = window
        if windowDataByUUID[window.id] != nil { windowDataByUUID[window.id] = window }
        onSave?(window)
    }

    func clearAllWindowsData() async {
        clearAllWindowsDataCalled += 1
    }

    func removeTabs(withIDs tabIDs: Set<UUID>) async throws {
        removeTabsCalledCount += 1
        if suspendRemoveTabs {
            await withCheckedContinuation {
                removeTabsContinuation = $0
                onRemoveTabs?()
            }
        }
        if let removeTabsError { throw removeTabsError }
        removedTabIDs.formUnion(tabIDs)
        fetchTabWindowData = fetchTabWindowData.map { removingTabs(tabIDs, from: $0) }
        saveWindowData = saveWindowData.map { removingTabs(tabIDs, from: $0) }
        windowDataByUUID = windowDataByUUID.mapValues { removingTabs(tabIDs, from: $0) }
    }

    func resumeRemoveTabs() {
        removeTabsContinuation?.resume()
        removeTabsContinuation = nil
        suspendRemoveTabs = false
    }

    private func windowData(for uuid: UUID) -> WindowData? {
        guard !unreadableWindowUUIDs.contains(uuid) else { return nil }
        return windowDataByUUID[uuid] ?? fetchTabWindowData
    }

    private func removingTabs(_ tabIDs: Set<UUID>, from window: WindowData) -> WindowData {
        let tabs = window.tabData.filter { !tabIDs.contains($0.id) }
        let activeTabID = tabIDs.contains(window.activeTabId)
            ? tabs.first?.id ?? window.activeTabId : window.activeTabId
        return WindowData(id: window.id, activeTabId: activeTabID, tabData: tabs)
    }

    var removeWindowDataExpectation: XCTestExpectation?

    /// Reached from unstructured `Task`s (see `WindowManager` and `MergeWindowsManager`), so the
    /// recording is hopped to the main actor that the tests read it from. Mutating these
    /// concurrently traps inside the standard library's Array buffer copy.
    func removeWindowData(forUUIDs: [WindowUUID]) async {
        await MainActor.run {
            removeWindowDataCalled += 1
            removedWindowDataUUIDs.append(contentsOf: forUUIDs)
            // Cleared before fulfilling so a late Task cannot over-fulfil an expectation, which traps.
            let expectation = removeWindowDataExpectation
            removeWindowDataExpectation = nil
            expectation?.fulfill()
        }
    }
}

// Utilities for mocking available tab window UUIDs in unit tests.
extension MockTabDataStore {
    func resetMockTabWindowUUIDs() {
        persistedTabWindowUUIDs.removeAll()
    }

    func injectMockTabWindowUUID(_ uuid: UUID) {
        persistedTabWindowUUIDs.append(uuid)
    }
}
