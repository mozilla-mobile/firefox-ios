// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common
import TabDataStore
import Shared
@testable import Client

final class TabManagerGroupMembershipTests: TabManagerTestsBase {
    @MainActor
    func testOneShotCreationInheritsMembershipBeforeCallback() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Group")
        let observer = MembershipObserver()
        subject.addDelegate(observer)

        let tab = subject.addTab(URLRequest(url: URL(string: "https://example.com")!), zombie: true, groupID: group)

        XCTAssertEqual(observer.added.map(\.tabID), [tab.tabUUID])
        XCTAssertEqual(observer.added.map(\.groupID), [group])
        XCTAssertEqual(tab.groupID, group)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testRemovingGroupMemberByIDUpdatesRuntimeAndPersistedMembership() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Work")
        let removed = subject.addTab(zombie: true, groupID: group)
        let survivor = subject.addTab(zombie: true, groupID: group)
        try await groups.savePendingChanges()

        subject.removeTab(removed.tabUUID)
        try await groups.savePendingChanges()

        XCTAssertEqual(subject.tabs.map(\.tabUUID), [survivor.tabUUID])
        XCTAssertNil(removed.groupID)
        XCTAssertNil(groups.groupID(for: removed.tabUUID))
        XCTAssertEqual(groups.tabIDs(in: group), [survivor.tabUUID])
        let snapshot = await mockGroupStorage.snapshot
        XCTAssertEqual(snapshot.groups.first?.tabIDs, [survivor.tabUUID])
    }

    @MainActor
    func testRemovingUnknownSavedTabOutsideRestorePreservesGroupMembership() async throws {
        let tabID = UUID().uuidString
        let group = TabGroup(title: "Saved", tabIDs: [tabID])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()

        subject.removeTab(tabID)
        try await groups.savePendingChanges()

        XCTAssertTrue(subject.tabs.isEmpty)
        XCTAssertEqual(groups.groupID(for: tabID), group.id)
        XCTAssertEqual(groups.tabIDs(in: group.id), [tabID])
        let writes = await mockGroupStorage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
    }

    @MainActor
    func testSavingTabMetadataDoesNotRewriteGroupStorage() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Work")
        let tab = subject.addTab(zombie: true, groupID: group)
        try await groups.savePendingChanges()
        let previousSaves = await mockGroupStorage.savedSnapshots.count
        subject.tabRestoreHasFinished = true
        let saved = expectation(description: "Tab metadata saved to existing window store")
        let tabID = tab.tabUUID
        mockTabStore.onSave = { window in
            XCTAssertEqual(window.tabData.first?.id.uuidString, tabID)
            XCTAssertEqual(window.tabData.first?.siteUrl, "https://example.com/latest")
            saved.fulfill()
        }
        tab.url = URL(string: "https://example.com/latest")

        subject.preserveTabs(immediate: true)
        await fulfillment(of: [saved], timeout: 5)
        try await groups.savePendingChanges()

        let saves = await mockGroupStorage.savedSnapshots.count
        XCTAssertEqual(saves, previousSaves)
    }

    @MainActor
    func testSavingTabsPreservesTheDisplayedGroupOrder() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Work")
        let first = subject.addTab(zombie: true, groupID: group)
        let last = subject.addTab(zombie: true, groupID: group)
        let inserted = subject.addTab(afterTab: first, zombie: true, groupID: group)
        let expectedOrder = [first.tabUUID, inserted.tabUUID, last.tabUUID]
        subject.tabRestoreHasFinished = true
        let saved = expectation(description: "Window tabs saved")
        mockTabStore.onSave = { _ in saved.fulfill() }

        subject.preserveTabs(immediate: true)
        await fulfillment(of: [saved], timeout: 5)
        try await groups.savePendingChanges()

        let snapshot = await mockGroupStorage.snapshot
        XCTAssertEqual(snapshot.groups.first?.tabIDs, expectedOrder)
    }

    @MainActor
    func testBothRestorePathsStitchMetadataIDsOntoExistingWindowRecords() async throws {
        for flag in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(flag)
            let data = getMockTabData(count: 2)
            let group = TabGroup(title: "Stored", tabIDs: data.reversed().map { $0.id.uuidString })
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let window = UUID()
            setSavedWindows([
                WindowData(id: window, activeTabId: data[0].id, tabData: [data[0]]),
                WindowData(id: UUID(), activeTabId: data[1].id, tabData: [data[1]])
            ])
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: window, groupManager: groups)
            let observer = MembershipObserver()
            subject.addDelegate(observer)
            let completed = XCTestExpectation(description: "Restore completed")
            AppEventQueue.wait(for: .tabRestoration(window)) { completed.fulfill() }

            subject.restoreTabs()
            await fulfillment(of: [completed], timeout: 10)

            XCTAssertEqual(subject.tabs.map(\.tabUUID), [data[0].id.uuidString])
            XCTAssertEqual(subject.tabs.first?.url?.absoluteString, data[0].siteUrl)
            XCTAssertEqual(subject.tabs.first?.lastTitle, data[0].title)
            XCTAssertEqual(subject.tabs.first?.groupID, group.id)
            XCTAssertEqual(observer.restoreCallCount, 1)
            XCTAssertEqual(observer.restored.map(\.tabID), [data[0].id.uuidString])
            XCTAssertEqual(observer.restored.map(\.groupID), [group.id])
            if flag {
                XCTAssertTrue(observer.added.isEmpty)
            } else {
                XCTAssertEqual(observer.added.map(\.tabID), [data[0].id.uuidString])
                XCTAssertEqual(observer.added.map(\.groupID), [group.id])
            }
            XCTAssertEqual(groups.tabIDs(in: group.id), group.tabIDs)
            let saves = await mockGroupStorage.savedSnapshots
            XCTAssertTrue(saves.isEmpty)
        }
    }

    @MainActor
    func testBothRestorePathsDoNotDuplicateGroupHostedElsewhere() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let first = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Other window")
        let tab = first.addTab(zombie: true, groupID: group)
        let data = try XCTUnwrap(first.tabDataForWindowMerge().first)
        for flag in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(flag)
            let window = UUID()
            setSavedWindows([WindowData(id: window, activeTabId: data.id, tabData: [data])])
            let second = createSubject(windowUUID: window, groupManager: groups)
            let completed = XCTestExpectation(description: "Restore completed")
            AppEventQueue.wait(for: .tabRestoration(window)) { completed.fulfill() }

            second.restoreTabs()
            await fulfillment(of: [completed], timeout: 10)

            XCTAssertFalse(second.tabs.contains(where: { $0.tabUUID == tab.tabUUID }))
            XCTAssertEqual(groups.activeWindow(for: group), first.windowUUID)
        }
        try await groups.savePendingChanges()
    }

    @MainActor
    func testSessionCleanupRetainsGroupMembershipIDs() async throws {
        let data = getMockTabData(count: 2)
        let group = TabGroup(title: "Stored", tabIDs: [data[1].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        let unreadableWindow = UUID()
        setSavedWindows([
            WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: [data[0]]),
            WindowData(id: unreadableWindow, activeTabId: data[1].id, tabData: [data[1]])
        ])
        mockTabStore.unreadableWindowUUIDs.insert(unreadableWindow)
        let cleaned = XCTestExpectation(description: "Session cleanup")
        let groupedID = data[1].id
        mockSessionStore.onCleanup = { ids in
            XCTAssertTrue(ids.contains(groupedID))
            cleaned.fulfill()
        }

        subject.restoreTabs()
        await fulfillment(of: [cleaned], timeout: 10)

        XCTAssertNil(groups.activeWindow(for: group.id))
        XCTAssertEqual(groups.tabIDs(in: group.id), [groupedID.uuidString])
        XCTAssertFalse(subject.tabs.contains(where: { $0.tabUUID == groupedID.uuidString }))
    }

    @MainActor
    func testGroupLoadFailureStillRestoresWindowTabsWithoutWritingGroupData() async throws {
        await mockGroupStorage.setFailure(load: true)
        let data = getMockTabData(count: 1)
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        mockTabStore.fetchTabWindowData = WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)
        let cleaned = expectation(description: "Session cleanup still runs")
        let tabID = data[0].id
        mockSessionStore.onCleanup = { ids in
            XCTAssertTrue(ids.contains(tabID))
            cleaned.fulfill()
        }
        let completed = XCTestExpectation(description: "Restore completed")
        AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }

        subject.restoreTabs()
        await fulfillment(of: [completed, cleaned], timeout: 10)

        XCTAssertEqual(subject.tabs.first?.tabUUID, data[0].id.uuidString)
        XCTAssertNil(subject.tabs.first?.groupID)
        let writes = await mockGroupStorage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
    }
    @MainActor
    func testRestoreTabs_withFlagDisabled_preservesCallbacksAndSkipsGroupStorage() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 1)
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups, isTabGroupsEnabled: false)
            setSavedWindows([WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)])
            let observer = MembershipObserver()
            subject.addDelegate(observer)
            let completed = expectation(description: "Restore completed with flag off")
            let cleaned = expectation(description: "Cleanup completed with flag off")
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }
            mockSessionStore.onCleanup = { _ in cleaned.fulfill() }

            subject.restoreTabs()
            await fulfillment(of: [completed, cleaned], timeout: 10)

            XCTAssertNil(subject.tabGroupManager)
            XCTAssertEqual(subject.tabs.map(\.tabUUID), [data[0].id.uuidString])
            XCTAssertEqual(observer.restored.first?.tabID, data[0].id.uuidString)
            if usesTabRestorer {
                XCTAssertTrue(observer.added.isEmpty)
            } else {
                XCTAssertEqual(observer.added.count, 1)
                XCTAssertNotEqual(observer.added.first?.tabID, data[0].id.uuidString)
            }
            let loads = await mockGroupStorage.loadCount
            let writes = await mockGroupStorage.savedSnapshots
            XCTAssertEqual(loads, 0)
            XCTAssertTrue(writes.isEmpty)
            for tab in subject.tabs { await tab.close() }
        }
    }

    @MainActor
    func testRestoreTabs_withFlagDisabled_keepsTheExistingRestoreSnapshotBehavior() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 1)
            let subject = createSubject(windowUUID: UUID(), isTabGroupsEnabled: false)
            mockTabStore.fetchTabWindowData = WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)
            let fetching = expectation(description: "Window fetch suspended")
            let completed = expectation(description: "Restore completed")
            mockTabStore.suspendFetch = true
            mockTabStore.onFetch = { fetching.fulfill() }
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }
            subject.restoreTabs()
            await fulfillment(of: [fetching], timeout: 10)
            let addedDuringRestore = subject.addTab(zombie: true)

            mockTabStore.resumeFetch()
            await fulfillment(of: [completed], timeout: 10)

            XCTAssertEqual(subject.tabs.map(\.tabUUID), [data[0].id.uuidString])
            XCTAssertFalse(subject.tabs.contains(addedDuringRestore))
            mockTabStore.onFetch = nil
            for tab in subject.tabs { await tab.close() }
        }
    }

    @MainActor
    func testTabAdmission_withGroupsEnabled_registersEachNewTabOnce() {
        let groups = MockTabGroupManager()
        groups.isLoaded = true
        let subject = createSubject(groupManager: groups)

        let tabs = (0..<25).map { _ in subject.addTab(zombie: true) }
        subject.removeTabs(Array(tabs.prefix(10)))

        XCTAssertEqual(groups.registeredTabIDs, tabs.map(\.tabUUID))
        XCTAssertEqual(groups.removedTabIDs, tabs.prefix(10).map(\.tabUUID))
    }

    @MainActor
    func testRestoreTabs_withNoGroups_skipsSavedTabInventory() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 1)
            await mockGroupStorage.setSnapshot(TabGroupSnapshot())
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            setSavedWindows([WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)])
            let observer = MembershipObserver()
            let tabStore = try XCTUnwrap(mockTabStore)
            let previousWindowReads = tabStore.fetchWindowDataCalledCount
            let previousInventoryReads = tabStore.fetchSavedTabIDsCalledCount
            var windowReadsAtRestore: Int?
            observer.onRestore = { windowReadsAtRestore = tabStore.fetchWindowDataCalledCount }
            subject.addDelegate(observer)
            let completed = expectation(description: "Restore completed")
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }

            subject.restoreTabs()
            await fulfillment(of: [completed], timeout: 10)

            XCTAssertEqual(subject.tabs.map(\.tabUUID), [data[0].id.uuidString])
            XCTAssertEqual(observer.restoreCallCount, 1)
            XCTAssertEqual(windowReadsAtRestore, previousWindowReads + 1)
            XCTAssertEqual(tabStore.fetchSavedTabIDsCalledCount, previousInventoryReads)
            for tab in subject.tabs { await tab.close() }
        }
    }

    @MainActor
    func testRestoreTabs_withGroupMembersInCurrentWindow_skipsSavedTabInventory() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 2)
            let groupsToRestore = data.map { TabGroup(title: "Stored", tabIDs: [$0.id.uuidString]) }
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: groupsToRestore))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            setSavedWindows([WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)])
            let observer = MembershipObserver()
            let tabStore = try XCTUnwrap(mockTabStore)
            let previousWindowReads = tabStore.fetchWindowDataCalledCount
            let previousInventoryReads = tabStore.fetchSavedTabIDsCalledCount
            var windowReadsAtRestore: Int?
            observer.onRestore = { windowReadsAtRestore = tabStore.fetchWindowDataCalledCount }
            subject.addDelegate(observer)
            let completed = expectation(description: "Restore completed")
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }

            subject.restoreTabs()
            await fulfillment(of: [completed], timeout: 10)

            XCTAssertEqual(subject.tabs.map(\.tabUUID), data.map { $0.id.uuidString })
            XCTAssertEqual(subject.tabs.compactMap(\.groupID), groupsToRestore.map(\.id))
            XCTAssertEqual(observer.restoreCallCount, 1)
            XCTAssertEqual(windowReadsAtRestore, previousWindowReads + 1)
            XCTAssertEqual(tabStore.fetchSavedTabIDsCalledCount, previousInventoryReads)
            for tab in subject.tabs { await tab.close() }
        }
    }

    @MainActor
    func testRestoreTabs_withMissingMembers_reconcilesAcrossAllSavedWindows() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 2)
            let missingID = UUID().uuidString
            let group = TabGroup(title: "Stored", tabIDs: [data[0].id.uuidString, missingID])
            let closedGroup = TabGroup(title: "Closed", tabIDs: [data[1].id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group, closedGroup]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            setSavedWindows([
                WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: [data[0]]),
                WindowData(id: UUID(), activeTabId: data[1].id, tabData: [data[1]])
            ])
            let completed = expectation(description: "Restore completed")
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }
            let previousInventoryReads = mockTabStore.fetchSavedTabIDsCalledCount

            subject.restoreTabs()
            await fulfillment(of: [completed], timeout: 10)
            try await groups.savePendingChanges()

            XCTAssertEqual(mockTabStore.fetchSavedTabIDsCalledCount, previousInventoryReads + 1)
            XCTAssertEqual(groups.tabIDs(in: group.id), [data[0].id.uuidString])
            XCTAssertEqual(groups.tabIDs(in: closedGroup.id), [data[1].id.uuidString])
            XCTAssertNil(groups.activeWindow(for: closedGroup.id))
            XCTAssertNil(groups.groupID(for: missingID))
            XCTAssertEqual(subject.tabs.first?.groupID, group.id)
            let saved = await mockGroupStorage.snapshot
            XCTAssertEqual(saved.groups.map(\.tabIDs), [[data[0].id.uuidString], [data[1].id.uuidString]])
            for tab in subject.tabs { await tab.close() }
        }
    }

    @MainActor
    func testRestoreTabs_withUnreadableSavedWindow_preservesUnverifiedMembership() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 1)
            let unreadableTabID = UUID().uuidString
            let group = TabGroup(title: "Stored", tabIDs: [data[0].id.uuidString, unreadableTabID])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            setSavedWindows([WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)])
            let unreadableWindow = UUID()
            mockTabStore.injectMockTabWindowUUID(unreadableWindow)
            mockTabStore.unreadableWindowUUIDs.insert(unreadableWindow)
            let completed = expectation(description: "Restore completed")
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }

            subject.restoreTabs()
            await fulfillment(of: [completed], timeout: 10)

            XCTAssertEqual(groups.tabIDs(in: group.id), group.tabIDs)
            XCTAssertEqual(groups.groupID(for: unreadableTabID), group.id)
            let writes = await mockGroupStorage.savedSnapshots
            XCTAssertTrue(writes.isEmpty)
            for tab in subject.tabs { await tab.close() }
        }
    }

    @MainActor
    func testRestoreTabs_withUngroupedTabClosedWhileFetching_keepsCurrentLiveTabs() async throws {
        try await assertTabClosedDuringWindowFetchIsNotRestored(isGrouped: false)
    }

    @MainActor
    func testRestoreTabs_withGroupedTabClosedWhileFetching_keepsCurrentLiveTabs() async throws {
        try await assertTabClosedDuringWindowFetchIsNotRestored(isGrouped: true)
    }

    @MainActor
    func testRestoreTabs_withGroupedTabClosedWhileLoadingMembership_doesNotRestoreClosedTab() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 2)
            let group = TabGroup(title: "Stored", tabIDs: data.map { $0.id.uuidString })
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            await mockGroupStorage.suspendNextLoad()
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            setSavedWindows([WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)])
            let completed = expectation(description: "Restore completed")
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }

            subject.restoreTabs()
            await mockGroupStorage.waitUntilLoading()
            subject.removeTab(data[0].id.uuidString)
            await mockGroupStorage.resumeLoad()
            await fulfillment(of: [completed], timeout: 10)

            XCTAssertEqual(subject.tabs.map(\.tabUUID), [data[1].id.uuidString])
            XCTAssertEqual(subject.tabs.first?.groupID, group.id)
            XCTAssertEqual(groups.tabIDs(in: group.id), [data[1].id.uuidString])
            XCTAssertNil(groups.groupID(for: data[0].id.uuidString))
            try await groups.savePendingChanges()
            for tab in subject.tabs { await tab.close() }
        }
    }

    @MainActor
    func testRestoreTabs_afterGroupLoadFailsInAnotherWindow_rebindsExistingTabsOnRetry() async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 2)
            let group = TabGroup(title: "Stored", tabIDs: [data[0].id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            await mockGroupStorage.setFailure(load: true)
            let groups = TabGroupManager(storage: mockGroupStorage)
            let first = createSubject(windowUUID: UUID(), groupManager: groups)
            let second = createSubject(windowUUID: UUID(), groupManager: groups)
            let windows: WindowManager = AppContainer.shared.resolve()
            windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: first), uuid: first.windowUUID)
            setSavedWindows([
                WindowData(id: first.windowUUID, activeTabId: data[0].id, tabData: [data[0]]),
                WindowData(id: second.windowUUID, activeTabId: data[1].id, tabData: [data[1]])
            ])
            let firstCompleted = expectation(description: "First window restored without group storage")
            AppEventQueue.wait(for: .tabRestoration(first.windowUUID)) { firstCompleted.fulfill() }
            first.restoreTabs()
            await fulfillment(of: [firstCompleted], timeout: 10)
            let tab = try XCTUnwrap(first.tabs.first)
            XCTAssertNil(tab.groupID)
            XCTAssertFalse(groups.isLoaded)
            await mockGroupStorage.setFailure()
            let secondCompleted = expectation(description: "Second window retries group storage")
            AppEventQueue.wait(for: .tabRestoration(second.windowUUID)) { secondCompleted.fulfill() }

            second.restoreTabs()
            await fulfillment(of: [secondCompleted], timeout: 10)

            XCTAssertEqual(tab.groupID, group.id)
            XCTAssertEqual(groups.activeWindow(for: group.id), first.windowUUID)
            try groups.moveTab(tab, to: nil)
            XCTAssertNil(tab.groupID)
            try await groups.savePendingChanges()
            for tab in first.tabs + second.tabs { await tab.close() }
        }
    }

    @MainActor
    func testRestoreTabGroupMembership_skipsWindowsWithDisabledOrDifferentManagers() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let otherGroups = TabGroupManager(storage: MockTabGroupStorage())
        let subject = createSubject(windowUUID: UUID(), groupManager: groups)
        let disabled = createSubject(windowUUID: UUID(), groupManager: groups, isTabGroupsEnabled: false)
        let other = createSubject(windowUUID: UUID(), groupManager: otherGroups)
        let tab = subject.addTab(zombie: true)
        let disabledTab = disabled.addTab(zombie: true)
        let otherTab = other.addTab(zombie: true)
        let group = TabGroup(title: "Stored", tabIDs: [tab.tabUUID, disabledTab.tabUUID, otherTab.tabUUID])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let windows: WindowManager = AppContainer.shared.resolve()
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: disabled), uuid: disabled.windowUUID)
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: other), uuid: other.windowUUID)

        try await subject.restoreTabGroupMembership()

        XCTAssertEqual(tab.groupID, group.id)
        XCTAssertNil(disabledTab.groupID)
        XCTAssertNil(otherTab.groupID)
        XCTAssertFalse(otherGroups.isLoaded)
    }

    @MainActor
    private func assertTabClosedDuringWindowFetchIsNotRestored(isGrouped: Bool) async throws {
        for usesTabRestorer in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let data = getMockTabData(count: 2)
            let memberIDs = isGrouped ? data.map { $0.id.uuidString } : [data[1].id.uuidString]
            let group = TabGroup(title: "Stored", tabIDs: memberIDs)
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            try await groups.restore()
            XCTAssertEqual(groups.groupID(for: data[0].id.uuidString), isGrouped ? group.id : nil)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            setSavedWindows([WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)])
            let fetching = expectation(description: "Window fetch suspended")
            let completed = expectation(description: "Restore completed")
            mockTabStore.suspendFetch = true
            mockTabStore.onFetch = { fetching.fulfill() }
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }
            subject.restoreTabs()
            await fulfillment(of: [fetching], timeout: 10)

            let addedDuringRestore = subject.addTab(zombie: true)
            subject.removeTab(data[0].id.uuidString)
            mockTabStore.resumeFetch()
            await fulfillment(of: [completed], timeout: 10)

            XCTAssertEqual(subject.tabs.map(\.tabUUID), [data[1].id.uuidString, addedDuringRestore.tabUUID])
            XCTAssertEqual(subject.tabs.first?.groupID, group.id)
            XCTAssertNil(addedDuringRestore.groupID)
            XCTAssertEqual(groups.tabIDs(in: group.id), [data[1].id.uuidString])
            XCTAssertNil(groups.groupID(for: data[0].id.uuidString))
            try await groups.savePendingChanges()
            mockTabStore.onFetch = nil
            for tab in subject.tabs { await tab.close() }
        }
    }

    private func setSavedWindows(_ windows: [WindowData]) {
        mockTabStore.resetMockTabWindowUUIDs()
        mockTabStore.windowDataByUUID = Dictionary(uniqueKeysWithValues: windows.map { ($0.id, $0) })
        mockTabStore.fetchTabWindowData = windows.first
        mockTabStore.unreadableWindowUUIDs.removeAll()
        for window in windows {
            mockTabStore.injectMockTabWindowUUID(window.id)
        }
    }
}

@MainActor
private final class MembershipObserver: TabManagerDelegate {
    struct Membership {
        let tabID: TabUUID
        let groupID: TabGroupID?
    }
    var added: [Membership] = []
    var restored: [Membership] = []
    var restoreCallCount = 0
    var onRestore: (() -> Void)?

    func tabManager(_ tabManager: TabManager, didAddTab tab: Tab, placeNextToParentTab: Bool, isRestoring: Bool) {
        added.append(Membership(tabID: tab.tabUUID, groupID: tab.groupID))
    }

    func tabManagerDidRestoreTabs(_ tabManager: TabManager) {
        restoreCallCount += 1
        restored = tabManager.tabs.map { Membership(tabID: $0.tabUUID, groupID: $0.groupID) }
        onRestore?()
    }
}
