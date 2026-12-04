// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common
import TabDataStore
import Shared
@testable import Client

final class TabGroupLifecycleTests: TabManagerTestsBase {
    @MainActor
    func testOpeningGroupActivatesWindowWithoutSelectingATab() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Existing")
        let tab = subject.addTab(zombie: true, groupID: group)
        let unrelated = subject.addTab(zombie: true)
        subject.selectTab(unrelated)
        let observer = LifecycleObserver()
        subject.addDelegate(observer)

        let host = try await subject.openTabGroup(group)
        _ = try await subject.openTabGroup(group)

        XCTAssertEqual(host, subject.windowUUID)
        XCTAssertEqual(groups.activeWindow(for: group), subject.windowUUID)
        XCTAssertEqual(subject.tabs, [tab, unrelated])
        XCTAssertTrue(subject.selectedTab === unrelated)
        XCTAssertTrue(observer.selections.isEmpty)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testOpeningGroup_whenRetryingWindowCloses_rebindsOtherLiveWindows() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let liveWindow = createSubject(windowUUID: UUID(), groupManager: groups)
        let closingWindow = createSubject(windowUUID: UUID(), groupManager: groups)
        let liveTab = liveWindow.addTab(zombie: true)
        let closingTab = closingWindow.addTab(zombie: true)
        let liveGroup = TabGroup(title: "Live", tabIDs: [liveTab.tabUUID])
        let closedGroup = TabGroup(title: "Closed", tabIDs: [closingTab.tabUUID])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [liveGroup, closedGroup]))
        await mockGroupStorage.setFailure(load: true)
        let windows: WindowManager = AppContainer.shared.resolve()
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: liveWindow), uuid: liveWindow.windowUUID)
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: closingWindow), uuid: closingWindow.windowUUID)
        do {
            try await liveWindow.restoreTabGroupMembership()
            XCTFail("Expected the initial group load to fail")
        } catch {
            guard case MockTabGroupStorage.Failure.load = error else { return XCTFail("Unexpected error: \(error)") }
        }
        XCTAssertNil(liveTab.groupID)
        await mockGroupStorage.setFailure()
        await mockGroupStorage.suspendNextLoad()
        let opening = Task { try await closingWindow.openTabGroup(closedGroup.id) }
        await mockGroupStorage.waitUntilLoading()

        windows.windowWillClose(uuid: closingWindow.windowUUID)
        await mockGroupStorage.resumeLoad()
        do {
            _ = try await opening.value
            XCTFail("A closed window cannot open groups")
        } catch {
            guard case TabGroupManager.GroupError.closedWindow = error else { return XCTFail("Unexpected error: \(error)") }
        }

        XCTAssertEqual(liveTab.groupID, liveGroup.id)
        XCTAssertEqual(groups.activeWindow(for: liveGroup.id), liveWindow.windowUUID)
        XCTAssertNil(closingTab.groupID)
        XCTAssertNil(groups.activeWindow(for: closedGroup.id))
        XCTAssertEqual(groups.tabIDs(in: closedGroup.id), [closingTab.tabUUID])
    }

    @MainActor
    func testOpeningUnrestoredGroupDoesNotCreateTabsOrClaimItsWindow() async throws {
        let group = TabGroup(title: "Stored", tabIDs: [UUID().uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)

        do {
            _ = try await subject.openTabGroup(group.id)
            XCTFail("The group's existing window tabs must be restored first")
        } catch {
            guard case TabGroupManager.GroupError.tabsNotLoaded = error else { return XCTFail("Unexpected error: \(error)") }
        }

        XCTAssertTrue(subject.tabs.isEmpty)
        XCTAssertNil(groups.activeWindow(for: group.id))
        XCTAssertEqual(groups.tabIDs(in: group.id), group.tabIDs)
    }

    @MainActor
    func testWindowMergePreservesMembershipAndUsesExistingTabRecords() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let source = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Work")
        let tab = source.addTab(URLRequest(url: URL(string: "https://example.com/first")!),
                                zombie: true,
                                groupID: group)
        tab.url = URL(string: "https://example.com/latest")
        let target = createSubject(windowUUID: UUID(), groupManager: groups)
        let sourceUUID = source.windowUUID
        let sourceSaved = expectation(description: "Emptied source window saved")
        mockTabStore.onSave = { window in
            if window.id == sourceUUID {
                XCTAssertTrue(window.tabData.isEmpty)
                sourceSaved.fulfill()
            }
        }

        target.addTabs(fromWindowMergeData: source.tabDataForWindowMerge())
        source.discardTabsMovedToAnotherWindow()
        source.prepareForWindowClose()

        let moved = try XCTUnwrap(target.tabs.first { $0.tabUUID == tab.tabUUID })
        XCTAssertEqual(moved.groupID, group)
        XCTAssertEqual(moved.url?.absoluteString, "https://example.com/latest")
        XCTAssertEqual(groups.activeWindow(for: group), target.windowUUID)
        XCTAssertEqual(groups.tabIDs(in: group), [tab.tabUUID])
        await fulfillment(of: [sourceSaved], timeout: 5)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testOpeningAlreadyActiveGroupReturnsHostWithoutChangingOtherWindow() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let first = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Active")
        let tab = first.addTab(zombie: true, groupID: group)
        let second = createSubject(windowUUID: UUID(), groupManager: groups)
        let otherTab = second.addTab(zombie: true)
        second.selectTab(otherTab)

        let host = try await second.openTabGroup(group)

        XCTAssertEqual(host, first.windowUUID)
        XCTAssertEqual(second.tabs, [otherTab])
        XCTAssertEqual(second.selectedTab, otherTab)
        XCTAssertEqual(first.tabs, [tab])
        try await groups.savePendingChanges()
    }

    @MainActor
    func testExplicitDeleteRemovesGroupAndLiveTabs() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Delete")
        let tab = subject.addTab(zombie: true, groupID: group)
        let unrelated = subject.addTab(zombie: true)
        subject.selectTab(tab)
        let observer = LifecycleObserver()
        subject.addDelegate(observer)

        try await subject.deleteTabGroup(group)

        XCTAssertFalse(subject.tabs.contains(tab))
        XCTAssertTrue(subject.tabs.contains(unrelated))
        XCTAssertTrue(groups.groups.isEmpty)
        XCTAssertTrue(groups.persistedTabIDs.isEmpty)
        XCTAssertTrue(subject.selectedTab === unrelated)
        XCTAssertEqual(observer.selections.count, 1)
        XCTAssertEqual(observer.selections.last?.tabID, unrelated.tabUUID)
        XCTAssertEqual(observer.selections.last?.previousTabID, tab.tabUUID)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testDeleteGroupReindexesSurvivingNormalAndPrivateSelections() async throws {
        mockProfile.prefs.setBool(true, forKey: PrefsKeys.Settings.closePrivateTabs)
        for isPrivate in [false, true] {
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(groupManager: groups)
            try await groups.restore()
            let group = try groups.createGroup(title: "Delete")
            let removed = subject.addTab(zombie: true, groupID: group)
            let survivor = subject.addTab(zombie: true, isPrivate: isPrivate)
            subject.selectTab(survivor)
            let observer = LifecycleObserver()
            subject.addDelegate(observer)

            try await subject.deleteTabGroup(group)

            XCTAssertEqual(subject.tabs, [survivor])
            XCTAssertTrue(subject.selectedTab === survivor)
            XCTAssertEqual(subject.selectedIndex, 0)
            XCTAssertEqual(observer.selections.count, 1)
            XCTAssertEqual(observer.selections.last?.previousTabID, survivor.tabUUID)
            XCTAssertFalse(subject.tabs.contains(removed))
            try await groups.savePendingChanges()
        }
    }

    @MainActor
    func testDeleteGroupCreatesUngroupedTabWhenNoNormalTabsRemain() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Delete")
        let first = subject.addTab(zombie: true, groupID: group)
        let selected = subject.addTab(zombie: true, groupID: group)
        subject.selectTab(selected)
        let observer = LifecycleObserver()
        subject.addDelegate(observer)

        try await subject.deleteTabGroup(group)

        let replacement = try XCTUnwrap(subject.selectedTab)
        XCTAssertEqual(subject.normalTabs, [replacement])
        XCTAssertNil(replacement.groupID)
        XCTAssertFalse([first.tabUUID, selected.tabUUID].contains(replacement.tabUUID))
        XCTAssertEqual(observer.selections.last?.previousTabID, selected.tabUUID)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testDeleteGroupCreatesUngroupedFallbackWhenOtherGroupsRemain() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let deletedGroup = try groups.createGroup(title: "Delete")
        let otherGroup = try groups.createGroup(title: "Keep")
        let selected = subject.addTab(zombie: true, groupID: deletedGroup)
        let otherTab = subject.addTab(zombie: true, groupID: otherGroup)
        subject.selectTab(selected)

        try await subject.deleteTabGroup(deletedGroup)

        let replacement = try XCTUnwrap(subject.selectedTab)
        XCTAssertNil(replacement.groupID)
        XCTAssertFalse(replacement === otherTab)
        XCTAssertEqual(subject.normalTabs.count, 2)
        XCTAssertTrue(subject.normalTabs.contains(otherTab))
        XCTAssertEqual(otherTab.groupID, otherGroup)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testDeleteGroupRepairsHostSelectionAndPreservesUnaffectedWindow() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let caller = createSubject(groupManager: groups)
        try await groups.restore()
        let privateTab = caller.addTab(zombie: true, isPrivate: true)
        caller.selectTab(privateTab)
        let callerObserver = LifecycleObserver()
        caller.addDelegate(callerObserver)
        let host = createSubject(windowUUID: UUID(), groupManager: groups)
        let group = try groups.createGroup(title: "Delete")
        let survivor = host.addTab(zombie: true)
        let selected = host.addTab(zombie: true, groupID: group)
        host.selectTab(selected)
        let hostObserver = LifecycleObserver()
        host.addDelegate(hostObserver)
        let windows: WindowManager = AppContainer.shared.resolve()
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: caller), uuid: caller.windowUUID)
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: host), uuid: host.windowUUID)

        try await caller.deleteTabGroup(group)

        XCTAssertEqual(host.tabs, [survivor])
        XCTAssertTrue(host.selectedTab === survivor)
        XCTAssertEqual(hostObserver.selections.last?.previousTabID, selected.tabUUID)
        XCTAssertEqual(caller.tabs, [privateTab])
        XCTAssertTrue(caller.selectedTab === privateTab)
        XCTAssertTrue(callerObserver.selections.isEmpty)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testDeletingGroupDuringBothRestorePathsExcludesUnrestoredMembers() async throws {
        for flag in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(flag)
            let data = getMockTabData(count: 2)
            let group = TabGroup(title: "Delete", tabIDs: [data[0].id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            mockTabStore.fetchTabWindowData = WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)
            mockTabStore.resetMockTabWindowUUIDs()
            mockTabStore.injectMockTabWindowUUID(subject.windowUUID)
            let fetching = XCTestExpectation(description: "Fetching window data")
            let completed = XCTestExpectation(description: "Restored")
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }
            mockTabStore.suspendFetch = true
            mockTabStore.onFetch = { fetching.fulfill() }
            subject.restoreTabs()
            await fulfillment(of: [fetching], timeout: 10)
            let caller = createSubject(windowUUID: UUID(), groupManager: groups)
            let windows: WindowManager = AppContainer.shared.resolve()
            windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: subject), uuid: subject.windowUUID)

            try await caller.deleteTabGroup(group.id)

            XCTAssertTrue(subject.tabs.isEmpty)
            XCTAssertTrue(caller.tabs.isEmpty)
            mockTabStore.resumeFetch()
            await fulfillment(of: [completed], timeout: 10)
            XCTAssertEqual(subject.tabs.map(\.tabUUID), [data[1].id.uuidString])
            XCTAssertEqual(subject.selectedTab?.tabUUID, data[1].id.uuidString)
            XCTAssertTrue(groups.groups.isEmpty)
            XCTAssertTrue(subject.tabRestoreHasFinished)
            windows.windowWillClose(uuid: subject.windowUUID)
            for tab in subject.tabs { await tab.close() }
            try await groups.savePendingChanges()
            mockTabStore.onFetch = nil
        }
    }

    @MainActor
    func testClosingWindowReleasesOnlyItsRuntimeOwnership() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let first = createSubject(groupManager: groups)
        try await groups.restore()
        let firstGroup = try groups.createGroup(title: "First")
        let secondGroup = try groups.createGroup(title: "Second")
        let firstTab = first.addTab(zombie: true, groupID: firstGroup)
        let second = createSubject(windowUUID: UUID(), groupManager: groups)
        let secondTab = second.addTab(zombie: true, groupID: secondGroup)
        try await groups.savePendingChanges()
        let previousSaves = await mockGroupStorage.savedSnapshots.count

        first.prepareForWindowClose()

        XCTAssertNil(groups.activeWindow(for: firstGroup))
        XCTAssertEqual(groups.activeWindow(for: secondGroup), second.windowUUID)
        XCTAssertEqual(groups.tabIDs(in: firstGroup), [firstTab.tabUUID])
        XCTAssertEqual(first.tabs, [firstTab])
        XCTAssertEqual(secondTab.groupID, secondGroup)
        let saves = await mockGroupStorage.savedSnapshots.count
        XCTAssertEqual(saves, previousSaves)
    }

    @MainActor
    func testOpeningDuringBothRestorePathsWaitsForExistingWindowTabs() async throws {
        for flag in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(flag)
            let data = getMockTabData(count: 1)
            let group = TabGroup(title: "Stored", tabIDs: [data[0].id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            mockTabStore.fetchTabWindowData = WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)
            mockTabStore.resetMockTabWindowUUIDs()
            mockTabStore.injectMockTabWindowUUID(subject.windowUUID)
            let fetching = XCTestExpectation(description: "Fetching window data")
            let completed = XCTestExpectation(description: "Restored")
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }
            mockTabStore.suspendFetch = true
            mockTabStore.onFetch = { fetching.fulfill() }
            subject.restoreTabs()
            await fulfillment(of: [fetching], timeout: 10)
            do {
                _ = try await subject.openTabGroup(group.id)
                XCTFail("Cannot construct a tab from membership alone")
            } catch {
                guard case TabGroupManager.GroupError.tabsNotLoaded = error else {
                    return XCTFail("Unexpected error: \(error)")
                }
            }
            XCTAssertTrue(subject.tabs.isEmpty)

            mockTabStore.resumeFetch()
            await fulfillment(of: [completed], timeout: 10)
            _ = try await subject.openTabGroup(group.id)

            XCTAssertEqual(subject.tabs.count, 1)
            XCTAssertEqual(subject.tabs.first?.groupID, group.id)
            XCTAssertEqual(subject.selectedTab?.tabUUID, data[0].id.uuidString)
            for tab in subject.tabs { await tab.close() }
        }
    }

    @MainActor
    func testClosingWindowDuringBothRestorePathsKeepsOnlyMembershipMetadata() async throws {
        for flag in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(flag)
            let data = getMockTabData(count: 1)
            let group = TabGroup(title: "Stored", tabIDs: [data[0].id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            mockTabStore.fetchTabWindowData = WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)
            mockTabStore.resetMockTabWindowUUIDs()
            mockTabStore.injectMockTabWindowUUID(subject.windowUUID)
            let fetching = XCTestExpectation(description: "Fetching window data")
            mockTabStore.suspendFetch = true
            mockTabStore.onFetch = { fetching.fulfill() }
            subject.restoreTabs()
            await fulfillment(of: [fetching], timeout: 10)

            subject.prepareForWindowClose()
            mockTabStore.resumeFetch()
            try await groups.restore()
            await Task.yield()

            XCTAssertNil(groups.activeWindow(for: group.id))
            XCTAssertTrue(subject.tabs.isEmpty)
            XCTAssertEqual(groups.tabIDs(in: group.id), group.tabIDs)
            do {
                _ = try await subject.openTabGroup(group.id)
                XCTFail("A closed window cannot open groups")
            } catch {
                guard case TabGroupManager.GroupError.closedWindow = error else {
                    return XCTFail("Unexpected error: \(error)")
                }
            }
        }
    }

    @MainActor
    func testDeleteTabGroup_withClosedWindow_removesSavedMembersBeforeRestoringWindow() async throws {
        let data = getMockTabData(count: 2)
        let group = TabGroup(title: "Delete", tabIDs: [data[0].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        let closedWindow = UUID()
        mockTabStore.fetchTabWindowData = WindowData(id: closedWindow, activeTabId: data[0].id, tabData: data)
        mockTabStore.injectMockTabWindowUUID(closedWindow)

        try await subject.deleteTabGroup(group.id)

        XCTAssertEqual(mockTabStore.removedTabIDs, [data[0].id])
        XCTAssertTrue(groups.groups.isEmpty)
        XCTAssertEqual(mockTabStore.fetchTabWindowData?.tabData.map(\.id), [data[1].id])
        let restored = createSubject(windowUUID: closedWindow, groupManager: groups)
        let completed = expectation(description: "Closed window restored")
        AppEventQueue.wait(for: .tabRestoration(closedWindow)) { completed.fulfill() }

        restored.restoreTabs()
        await fulfillment(of: [completed], timeout: 10)

        XCTAssertEqual(restored.tabs.map(\.tabUUID), [data[1].id.uuidString])
        for tab in restored.tabs { await tab.close() }
    }

    @MainActor
    func testDeleteTabGroup_withSavedTabRemovalFailure_preservesGroupAndLiveTabsForRetry() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Keep until saved")
        let tab = subject.addTab(zombie: true, groupID: group)
        subject.selectTab(tab)
        try await groups.savePendingChanges()
        let expectedGroups = groups.groups
        let savedCount = await mockGroupStorage.savedSnapshots.count
        mockTabStore.removeTabsError = LifecycleFailure.save

        do {
            try await subject.deleteTabGroup(group)
            XCTFail("Expected saved tab removal to fail")
        } catch {
            guard case LifecycleFailure.save = error else { return XCTFail("Unexpected error: \(error)") }
        }

        XCTAssertEqual(groups.groups, expectedGroups)
        XCTAssertEqual(groups.activeWindow(for: group), subject.windowUUID)
        XCTAssertEqual(subject.tabs, [tab])
        XCTAssertTrue(subject.selectedTab === tab)
        let writesAfterFailure = await mockGroupStorage.savedSnapshots.count
        XCTAssertEqual(writesAfterFailure, savedCount)
        mockTabStore.removeTabsError = nil

        try await subject.deleteTabGroup(group)

        XCTAssertTrue(groups.groups.isEmpty)
        XCTAssertFalse(subject.tabs.contains(tab))
    }

    @MainActor
    func testDeleteTabGroup_withAnotherWindow_removesSavedRecordsBeforeLiveTabsAndMetadata() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Delete")
        let tab = subject.addTab(zombie: true, groupID: group)
        let otherWindow = DeletedGroupObserver(windowUUID: UUID())
        let store = try XCTUnwrap(mockTabStore)
        otherWindow.onRemoveTabs = {
            XCTAssertEqual(store.removeTabsCalledCount, 1)
            XCTAssertTrue(groups.groups.contains { $0.id == group })
            XCTAssertEqual(subject.tabs, [tab])
        }
        let windows: WindowManager = AppContainer.shared.resolve()
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: otherWindow), uuid: otherWindow.windowUUID)

        try await subject.deleteTabGroup(group)

        XCTAssertEqual(otherWindow.removedDeletedGroupTabIDs, [tab.tabUUID])
        XCTAssertEqual(mockTabStore.removeTabsCalledCount, 1)
        XCTAssertEqual(mockTabStore.removedTabIDs, [try XCTUnwrap(UUID(uuidString: tab.tabUUID))])
        XCTAssertTrue(groups.groups.isEmpty)
        XCTAssertFalse(subject.tabs.contains(tab))
    }

    @MainActor
    func testDeleteTabGroup_whenWindowClosesDuringSavedRemoval_doesNotCreateOrSelectTabs() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let group = try groups.createGroup(title: "Delete")
        let subject = createSubject(groupManager: groups)
        let tab = subject.addTab(zombie: true, groupID: group)
        subject.selectTab(tab)
        try await groups.savePendingChanges()
        subject.tabRestoreHasFinished = true
        let tabID = try XCTUnwrap(UUID(uuidString: tab.tabUUID))
        mockTabStore.fetchTabWindowData = WindowData(id: subject.windowUUID,
                                                     activeTabId: tabID,
                                                     tabData: subject.tabDataForWindowMerge())
        let observer = LifecycleObserver()
        subject.addDelegate(observer)
        let removing = expectation(description: "Saved tab removal suspended")
        mockTabStore.suspendRemoveTabs = true
        mockTabStore.onRemoveTabs = { removing.fulfill() }
        let deletion = Task { try await subject.deleteTabGroup(group) }
        await fulfillment(of: [removing], timeout: 5)

        subject.prepareForWindowClose()
        mockTabStore.resumeRemoveTabs()
        try await deletion.value

        XCTAssertTrue(groups.groups.isEmpty)
        XCTAssertEqual(mockTabStore.removedTabIDs, [tabID])
        XCTAssertTrue(mockTabStore.fetchTabWindowData?.tabData.isEmpty == true)
        XCTAssertEqual(subject.tabs, [tab])
        XCTAssertTrue(subject.selectedTab === tab)
        XCTAssertTrue(observer.selections.isEmpty)
        await tab.close()
    }

    @MainActor
    func testLifecycleActions_withFeatureDisabled_preserveTabsAndSkipPersistence() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let group = try groups.createGroup(title: "Disabled")
        try await groups.savePendingChanges()
        let subject = createSubject(groupManager: groups, isTabGroupsEnabled: false)
        let tab = subject.addTab(zombie: true, groupID: group)
        subject.selectTab(tab)
        subject.isRestoringTabs = true
        let writes = await mockGroupStorage.savedSnapshots.count
        let loads = await mockGroupStorage.loadCount
        let sessionWrites = mockSessionStore.saveTabSessionCallCount

        let host = try await subject.openTabGroup(group)
        try await subject.deleteTabGroup(group)
        subject.removeTabsFromDeletedGroup(withIDs: [tab.tabUUID])
        subject.prepareForWindowClose()

        XCTAssertEqual(host, subject.windowUUID)
        XCTAssertNil(subject.tabGroupManager)
        XCTAssertEqual(subject.tabs, [tab])
        XCTAssertEqual(tab.groupID, group)
        XCTAssertTrue(subject.selectedTab === tab)
        XCTAssertTrue(subject.isRestoringTabs)
        XCTAssertFalse(subject.tabRestoreHasFinished)
        XCTAssertEqual(groups.groups.map(\.id), [group])
        XCTAssertEqual(mockTabStore.removeTabsCalledCount, 0)
        XCTAssertEqual(mockSessionStore.saveTabSessionCallCount, sessionWrites)
        let finalWrites = await mockGroupStorage.savedSnapshots.count
        let finalLoads = await mockGroupStorage.loadCount
        XCTAssertEqual(finalWrites, writes)
        XCTAssertEqual(finalLoads, loads)
    }
    @MainActor
    func testClosingWindowPreservesGroupOrderAfterMovingABackgroundTab() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Work")
        let first = subject.addTab(zombie: true)
        let last = subject.addTab(zombie: true, groupID: group)
        try groups.moveTab(first, to: group)

        subject.prepareForWindowClose()
        try await groups.savePendingChanges()

        let snapshot = await mockGroupStorage.snapshot
        XCTAssertEqual(snapshot.groups.first?.tabIDs, [first.tabUUID, last.tabUUID])
        XCTAssertNil(groups.activeWindow(for: group))
    }
}

@MainActor
private final class LifecycleObserver: TabManagerDelegate {
    struct Selection {
        let tabID: TabUUID
        let previousTabID: TabUUID?
    }
    var selections: [Selection] = []

    func tabManager(_ tabManager: TabManager,
                    didSelectedTabChange selectedTab: Tab,
                    previousTab: Tab?,
                    isRestoring: Bool) {
        selections.append(Selection(tabID: selectedTab.tabUUID, previousTabID: previousTab?.tabUUID))
    }
}

private enum LifecycleFailure: Error {
    case save
}

private final class DeletedGroupObserver: MockTabManager {
    var onRemoveTabs: (() -> Void)?

    override func removeTabsFromDeletedGroup(withIDs tabIDs: Set<TabUUID>) {
        onRemoveTabs?()
        super.removeTabsFromDeletedGroup(withIDs: tabIDs)
    }
}
