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
    func testOpeningGroupWithMissingSavedMembersDoesNotCreateTabsOrClaimItsWindow() async throws {
        let group = TabGroup(title: "Stored", tabIDs: [UUID().uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)

        do {
            _ = try await subject.openTabGroup(group.id)
            XCTFail("A missing tab record cannot be reconstructed")
        } catch {
            XCTAssertFalse(error is TabGroupManager.GroupError)
        }

        XCTAssertTrue(subject.tabs.isEmpty)
        XCTAssertNil(groups.activeWindow(for: group.id))
        XCTAssertEqual(groups.tabIDs(in: group.id), group.tabIDs)
    }

    @MainActor
    func testOpeningClosedGroupRestoresOrderedTabRecordsWithoutSelectingOrDuplicatingThem() async throws {
        let data = getMockTabData(count: 3)
        let originalWindow = UUID()
        mockTabStore.windowDataByUUID[originalWindow] = WindowData(id: originalWindow,
                                                                   activeTabId: data[0].id,
                                                                   tabData: data)
        let group = TabGroup(title: "Saved", tabIDs: [data[1].id.uuidString, data[0].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        let unrelated = subject.addTab(zombie: true)
        subject.selectTab(unrelated)
        let observer = LifecycleObserver()
        subject.addDelegate(observer)
        let screenshots = expectation(description: "Restored tab screenshot keys")
        screenshots.expectedFulfillmentCount = 2
        mockDiskImageStore.onGetImageForKey = { screenshots.fulfill() }

        let host = try await subject.openTabGroup(group.id)
        _ = try await subject.openTabGroup(group.id)
        await fulfillment(of: [screenshots], timeout: 5)

        XCTAssertEqual(host, subject.windowUUID)
        XCTAssertEqual(subject.tabs.map(\.tabUUID), [unrelated.tabUUID] + group.tabIDs)
        XCTAssertEqual(subject.tabs.dropFirst().map(\.groupID), [group.id, group.id])
        XCTAssertEqual(subject.tabs[1].url?.absoluteString, data[1].siteUrl)
        XCTAssertEqual(subject.tabs[1].lastTitle, data[1].title)
        XCTAssertTrue(subject.tabs.dropFirst().allSatisfy { $0.webView == nil })
        XCTAssertTrue(subject.selectedTab === unrelated)
        XCTAssertTrue(observer.selections.isEmpty)
        XCTAssertEqual(Set(mockDiskImageStore.getImageForKeyCalls), Set(group.tabIDs))
        XCTAssertEqual(mockTabStore.windowDataByUUID[originalWindow]?.tabData.map(\.id), [data[2].id])
        XCTAssertEqual(groups.activeWindow(for: group.id), subject.windowUUID)
        XCTAssertEqual(mockTabStore.moveTabsCalledCount, 1)
        XCTAssertTrue(mockTabStore.removedTabIDs.isEmpty)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testOpeningClosedGroupKeepsTheOriginalSessionStoreKey() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let source = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "History")
        let original = source.addTab(zombie: true, groupID: group)
        let webView = MockTabWebView(tab: original)
        let history = Data([1, 2, 3])
        webView.mockInteractionState = history
        original.webView = webView
        let data = source.tabDataForWindowMerge()
        mockTabStore.windowDataByUUID[source.windowUUID] = WindowData(id: source.windowUUID,
                                                                      activeTabId: data[0].id,
                                                                      tabData: data)
        source.prepareForWindowClose()
        let target = createSubject(windowUUID: UUID(), groupManager: groups)

        _ = try await target.openTabGroup(group)
        let restored = try XCTUnwrap(target.tabs.first)
        mockSessionStore.fetchedSessionData = nil
        target.selectTab(restored)

        XCTAssertEqual(restored.tabUUID, original.tabUUID)
        XCTAssertEqual(mockSessionStore.fetchTabSessionCalls, [data[0].id])
        XCTAssertEqual(mockSessionStore.tabID, data[0].id)
        XCTAssertEqual(mockSessionStore.sessionData, history)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testConcurrentOpeningOfClosedGroupProtectsMembershipAndUsesOneWindow() async throws {
        let data = getMockTabData(count: 1)
        let storedWindow = UUID()
        mockTabStore.windowDataByUUID[storedWindow] = WindowData(id: storedWindow,
                                                                 activeTabId: data[0].id,
                                                                 tabData: data)
        let group = TabGroup(title: "Saved", tabIDs: [data[0].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let first = createSubject(groupManager: groups)
        let second = createSubject(windowUUID: UUID(), groupManager: groups)
        mockTabStore.suspendMoveTabs = true
        let started = expectation(description: "Saved group transfer started")
        mockTabStore.onMoveTabs = { started.fulfill() }
        let opening = Task { try await first.openTabGroup(group.id) }
        await fulfillment(of: [started], timeout: 5)
        let secondOpening = Task { try await second.openTabGroup(group.id) }
        XCTAssertFalse(groups.canRestoreTab(data[0].id.uuidString, in: second.windowUUID))
        groups.reconcileMembership(with: [])
        XCTAssertEqual(groups.tabIDs(in: group.id), group.tabIDs)

        mockTabStore.resumeMoveTabs()
        let firstHost = try await opening.value
        let secondHost = try await secondOpening.value

        XCTAssertEqual(firstHost, first.windowUUID)
        XCTAssertEqual(secondHost, first.windowUUID)
        XCTAssertEqual(first.tabs.map(\.tabUUID), group.tabIDs)
        XCTAssertTrue(second.tabs.isEmpty)
        XCTAssertEqual(mockTabStore.moveTabsCalledCount, 1)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testOpeningClosedGroup_whenRequesterCloses_preservesNewAndTransferredTabsWithoutClaimingHost() async throws {
        let data = getMockTabData(count: 1)
        let storedWindow = UUID()
        mockTabStore.windowDataByUUID[storedWindow] = WindowData(id: storedWindow,
                                                                 activeTabId: data[0].id,
                                                                 tabData: data)
        let group = TabGroup(title: "Saved", tabIDs: [data[0].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        subject.tabRestoreHasFinished = true
        mockTabStore.suspendMoveTabs = true
        let started = expectation(description: "Saved group transfer started")
        mockTabStore.onMoveTabs = { started.fulfill() }
        let opening = Task { try await subject.openTabGroup(group.id) }
        await fulfillment(of: [started], timeout: 5)
        let newTab = subject.addTab(zombie: true)
        subject.prepareForWindowClose()

        mockTabStore.resumeMoveTabs()
        do {
            _ = try await opening.value
            XCTFail("A closed requester cannot activate a group")
        } catch {
            guard case TabGroupManager.GroupError.closedWindow = error else { return XCTFail("Unexpected error: \(error)") }
        }

        XCTAssertEqual(subject.tabs, [newTab])
        XCTAssertNil(groups.activeWindow(for: group.id))
        XCTAssertEqual(mockTabStore.windowDataByUUID[subject.windowUUID]?.tabData.map(\.id),
                       [try XCTUnwrap(UUID(uuidString: newTab.tabUUID)), data[0].id])
        let otherWindow = createSubject(windowUUID: UUID(), groupManager: groups)
        _ = try await otherWindow.openTabGroup(group.id)
        XCTAssertEqual(otherWindow.tabs.map(\.tabUUID), group.tabIDs)
        XCTAssertEqual(groups.activeWindow(for: group.id), otherWindow.windowUUID)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testOpeningClosedGroup_whenRequesterClosesDuringFinalSave_preservesTheLatestTabs() async throws {
        let data = getMockTabData(count: 1)
        let storedWindow = UUID()
        mockTabStore.windowDataByUUID[storedWindow] = WindowData(id: storedWindow,
                                                                 activeTabId: data[0].id,
                                                                 tabData: data)
        let group = TabGroup(title: "Saved", tabIDs: [data[0].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        subject.tabRestoreHasFinished = true
        mockTabStore.suspendNextSave = true
        let saving = expectation(description: "Final destination snapshot is being saved")
        mockTabStore.onSaving = { saving.fulfill() }
        let opening = Task { try await subject.openTabGroup(group.id) }
        await fulfillment(of: [saving], timeout: 5)
        let newTab = subject.addTab(zombie: true)
        subject.prepareForWindowClose()

        mockTabStore.resumeSave()
        do {
            _ = try await opening.value
            XCTFail("A closed requester cannot activate a group")
        } catch {
            guard case TabGroupManager.GroupError.closedWindow = error else { return XCTFail("Unexpected error: \(error)") }
        }

        XCTAssertNil(groups.activeWindow(for: group.id))
        XCTAssertEqual(mockTabStore.windowDataByUUID[subject.windowUUID]?.tabData.map(\.id),
                       [data[0].id, try XCTUnwrap(UUID(uuidString: newTab.tabUUID))])
        try await groups.savePendingChanges()
    }

    @MainActor
    func testDeletingAGroupDuringReopeningWaitsThenDeletesTransferredMembers() async throws {
        let data = getMockTabData(count: 1)
        let storedWindow = UUID()
        mockTabStore.windowDataByUUID[storedWindow] = WindowData(id: storedWindow,
                                                                 activeTabId: data[0].id,
                                                                 tabData: data)
        let group = TabGroup(title: "Saved", tabIDs: [data[0].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        mockTabStore.suspendMoveTabs = true
        let started = expectation(description: "Saved group transfer started")
        mockTabStore.onMoveTabs = { started.fulfill() }
        let opening = Task { try await subject.openTabGroup(group.id) }
        await fulfillment(of: [started], timeout: 5)
        XCTAssertThrowsError(try groups.deleteGroup(group.id))
        let deleting = expectation(description: "Deletion requested during reopening")
        let deletion = Task {
            deleting.fulfill()
            try await subject.deleteTabGroup(group.id)
        }
        await fulfillment(of: [deleting], timeout: 5)
        XCTAssertEqual(mockTabStore.removeTabsCalledCount, 0)

        mockTabStore.resumeMoveTabs()
        _ = try await opening.value
        try await deletion.value

        XCTAssertTrue(groups.groups.isEmpty)
        XCTAssertFalse(subject.tabs.contains { $0.tabUUID == data[0].id.uuidString })
        XCTAssertTrue(mockTabStore.windowDataByUUID.values.allSatisfy { window in
            !window.tabData.contains { $0.id == data[0].id }
        })
        XCTAssertEqual(mockTabStore.removedTabIDs, [data[0].id])
    }

    @MainActor
    func testRestoringDuplicateSavedGroupCopiesAfterRestartAdmitsMembersInOnlyOneWindow() async throws {
        for flag in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(flag)
            let data = getMockTabData(count: 1)
            let group = TabGroup(title: "Saved", tabIDs: [data[0].id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let first = createSubject(windowUUID: UUID(), groupManager: groups)
            let second = createSubject(windowUUID: UUID(), groupManager: groups)
            mockTabStore.resetMockTabWindowUUIDs()
            for subject in [first, second] {
                mockTabStore.windowDataByUUID[subject.windowUUID] = WindowData(id: subject.windowUUID,
                                                                               activeTabId: data[0].id,
                                                                               tabData: data)
                mockTabStore.injectMockTabWindowUUID(subject.windowUUID)
            }
            for subject in [first, second] {
                let completed = expectation(description: "Window restored")
                AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }
                subject.restoreTabs()
                await fulfillment(of: [completed], timeout: 10)
            }

            let members = (first.tabs + second.tabs).filter { $0.tabUUID == data[0].id.uuidString }
            XCTAssertEqual(members.count, 1)
            XCTAssertEqual(groups.activeWindow(for: group.id), first.windowUUID)
            for subject in [first, second] {
                subject.prepareForWindowClose()
                for tab in subject.tabs { await tab.close() }
            }
            try await groups.savePendingChanges()
        }
    }

    @MainActor
    func testOpeningDifferentClosedGroupsInOneWindowPreservesBothTransfers() async throws {
        let data = getMockTabData(count: 2)
        let storedWindow = UUID()
        mockTabStore.windowDataByUUID[storedWindow] = WindowData(id: storedWindow,
                                                                 activeTabId: data[0].id,
                                                                 tabData: data)
        let first = TabGroup(title: "First", tabIDs: [data[0].id.uuidString])
        let second = TabGroup(title: "Second", tabIDs: [data[1].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [first, second]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject = createSubject(groupManager: groups)
        mockTabStore.suspendMoveTabs = true
        let started = expectation(description: "First group transfer started")
        mockTabStore.onMoveTabs = { started.fulfill() }
        let firstOpening = Task { try await subject.openTabGroup(first.id) }
        await fulfillment(of: [started], timeout: 5)
        let requested = expectation(description: "Second group requested while the first is transferring")
        let secondOpening = Task {
            requested.fulfill()
            return try await subject.openTabGroup(second.id)
        }
        await fulfillment(of: [requested], timeout: 5)
        XCTAssertEqual(mockTabStore.moveTabsCalledCount, 1)

        mockTabStore.resumeMoveTabs()
        _ = try await firstOpening.value
        _ = try await secondOpening.value

        XCTAssertEqual(subject.tabs.map(\.tabUUID), data.map { $0.id.uuidString })
        XCTAssertEqual(mockTabStore.windowDataByUUID[subject.windowUUID]?.tabData.map(\.id), data.map(\.id))
        XCTAssertEqual(groups.activeWindow(for: first.id), subject.windowUUID)
        XCTAssertEqual(groups.activeWindow(for: second.id), subject.windowUUID)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testReconciliationOverlappingAClosedRequesterTransferPreservesDurableMembers() async throws {
        let data = getMockTabData(count: 1)
        let storedWindow = UUID()
        let group = TabGroup(title: "Saved", tabIDs: [data[0].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let requester = createSubject(windowUUID: UUID(), groupManager: groups)
        let reader = createSubject(windowUUID: UUID(), groupManager: groups)
        mockTabStore.windowDataByUUID = [
            storedWindow: WindowData(id: storedWindow, activeTabId: data[0].id, tabData: data),
            requester.windowUUID: WindowData(id: requester.windowUUID, activeTabId: data[0].id, tabData: []),
            reader.windowUUID: WindowData(id: reader.windowUUID, activeTabId: data[0].id, tabData: [])
        ]
        for windowID in mockTabStore.windowDataByUUID.keys { mockTabStore.injectMockTabWindowUUID(windowID) }
        mockTabStore.suspendSavedTabIDs = true
        let captured = expectation(description: "Consistent saved tab inventory captured")
        mockTabStore.onFetchSavedTabIDs = { captured.fulfill() }
        let completed = expectation(description: "Reader restored")
        AppEventQueue.wait(for: .tabRestoration(reader.windowUUID)) { completed.fulfill() }
        reader.restoreTabs()
        await fulfillment(of: [captured], timeout: 5)
        mockTabStore.suspendMoveTabs = true
        let moving = expectation(description: "Group transfer started")
        mockTabStore.onMoveTabs = { moving.fulfill() }
        let opening = Task { try await requester.openTabGroup(group.id) }
        await fulfillment(of: [moving], timeout: 5)
        requester.prepareForWindowClose()
        mockTabStore.resumeMoveTabs()
        do {
            _ = try await opening.value
            XCTFail("A closed requester cannot activate a group")
        } catch {
            guard case TabGroupManager.GroupError.closedWindow = error else { return XCTFail("Unexpected error: \(error)") }
        }

        mockTabStore.resumeSavedTabIDs()
        await fulfillment(of: [completed], timeout: 10)

        XCTAssertEqual(groups.tabIDs(in: group.id), group.tabIDs)
        XCTAssertNil(groups.activeWindow(for: group.id))
        XCTAssertEqual(mockTabStore.windowDataByUUID[requester.windowUUID]?.tabData.map(\.id), data.map(\.id))
        for tab in reader.tabs { await tab.close() }
        try await groups.savePendingChanges()
    }

    @MainActor
    func testForeignRestoreDuringOpeningCannotClaimTheRequestingWindowsGroup() async throws {
        for flag in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(flag)
            let data = getMockTabData(count: 1)
            let group = TabGroup(title: "Stored", tabIDs: [data[0].id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let requester = createSubject(windowUUID: UUID(), groupManager: groups)
            let foreign = createSubject(windowUUID: UUID(), groupManager: groups)
            mockTabStore.windowDataByUUID[foreign.windowUUID] = WindowData(id: foreign.windowUUID,
                                                                           activeTabId: data[0].id,
                                                                           tabData: data)
            mockTabStore.resetMockTabWindowUUIDs()
            mockTabStore.injectMockTabWindowUUID(foreign.windowUUID)
            mockTabStore.suspendMoveTabs = true
            let moving = expectation(description: "Group transfer started")
            mockTabStore.onMoveTabs = { moving.fulfill() }
            let opening = Task { try await requester.openTabGroup(group.id) }
            await fulfillment(of: [moving], timeout: 5)
            let restored = expectation(description: "Other window restored")
            AppEventQueue.wait(for: .tabRestoration(foreign.windowUUID)) { restored.fulfill() }

            foreign.restoreTabs()
            await fulfillment(of: [restored], timeout: 10)
            XCTAssertNil(groups.activeWindow(for: group.id))
            XCTAssertFalse(foreign.tabs.contains { $0.tabUUID == data[0].id.uuidString })
            mockTabStore.resumeMoveTabs()
            let host = try await opening.value

            XCTAssertEqual(host, requester.windowUUID)
            XCTAssertEqual(groups.activeWindow(for: group.id), requester.windowUUID)
            XCTAssertEqual(requester.tabs.map(\.tabUUID), group.tabIDs)
            foreign.prepareForWindowClose()
            for tab in foreign.tabs { await tab.close() }
            try await groups.savePendingChanges()
        }
    }

    @MainActor
    func testLiveWaiterReopensGroupWhenTheFirstRequestingWindowCloses() async throws {
        let data = getMockTabData(count: 1)
        let storedWindow = UUID()
        mockTabStore.windowDataByUUID[storedWindow] = WindowData(id: storedWindow,
                                                                 activeTabId: data[0].id,
                                                                 tabData: data)
        let group = TabGroup(title: "Stored", tabIDs: [data[0].id.uuidString])
        await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let groups = TabGroupManager(storage: mockGroupStorage)
        let first = createSubject(windowUUID: UUID(), groupManager: groups)
        let waiter = createSubject(windowUUID: UUID(), groupManager: groups)
        mockTabStore.suspendMoveTabs = true
        let moving = expectation(description: "First transfer started")
        mockTabStore.onMoveTabs = { moving.fulfill() }
        let opening = Task { try await first.openTabGroup(group.id) }
        await fulfillment(of: [moving], timeout: 5)
        let requested = expectation(description: "Live waiter requested the same group")
        let waiting = Task {
            requested.fulfill()
            return try await waiter.openTabGroup(group.id)
        }
        await fulfillment(of: [requested], timeout: 5)
        first.prepareForWindowClose()

        mockTabStore.resumeMoveTabs()
        do {
            _ = try await opening.value
            XCTFail("The first requester closed")
        } catch {
            guard case TabGroupManager.GroupError.closedWindow = error else { return XCTFail("Unexpected error: \(error)") }
        }
        let host = try await waiting.value

        XCTAssertEqual(host, waiter.windowUUID)
        XCTAssertEqual(waiter.tabs.map(\.tabUUID), group.tabIDs)
        XCTAssertTrue(first.tabs.isEmpty)
        XCTAssertEqual(groups.activeWindow(for: group.id), waiter.windowUUID)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testCleanupFailureThenBackgroundUpdateSurvivesColdRestoreAndLaterReopenInBothPaths() async throws {
        let original = getMockTabData(count: 1)[0]
        let sourceID = UUID()
        let destinationID = UUID()
        let files = ReopeningTabFileManager()
        addTeardownBlock { files.removeTestDirectory() }
        let source = WindowData(id: sourceID, activeTabId: original.id, tabData: [original])
        try files.writeWindowData(windowData: source, to: files.windowURL(sourceID))
        try files.writeWindowData(windowData: source, to: files.windowURL(sourceID, isBackup: true))
        files.failingWriteURLs = [files.windowURL(sourceID), files.windowURL(sourceID, isBackup: true)]
        let originalStore = DefaultTabDataStore(fileManager: files)
        let moved = try await originalStore.moveTabs(withIDs: [original.id],
                                                     to: WindowData(id: destinationID, activeTabId: original.id, tabData: []))
        XCTAssertNotNil(moved.cleanupError)
        let updated = TabData(id: original.id,
                              title: "Background update",
                              siteUrl: "https://example.com/updated",
                              faviconURL: nil,
                              isPrivate: false,
                              lastUsedTime: original.lastUsedTime,
                              createdAtTime: original.createdAtTime,
                              temporaryDocumentSession: [:])
        await originalStore.saveWindowData(window: WindowData(id: destinationID,
                                                              activeTabId: original.id,
                                                              tabData: [updated]), forced: true)
        for (usesTabRestorer, groupsEnabled) in [(false, false), (true, false), (false, true), (true, true)] {
            AppEventQueue.reset()
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let restartedFiles = try files.copyToFreshProfile()
            addTeardownBlock { restartedFiles.removeTestDirectory() }
            let group = TabGroup(title: "Stored", tabIDs: [original.id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let sourceStore = DefaultTabDataStore(fileManager: restartedFiles)
            let destinationStore = DefaultTabDataStore(fileManager: restartedFiles)
            let sourceManager = createSubject(windowUUID: sourceID,
                                              groupManager: groups,
                                              tabDataStore: sourceStore,
                                              isTabGroupsEnabled: groupsEnabled)
            let destinationManager = createSubject(windowUUID: destinationID,
                                                   groupManager: groups,
                                                   tabDataStore: destinationStore,
                                                   isTabGroupsEnabled: groupsEnabled)
            for manager in [sourceManager, destinationManager] {
                let restored = expectation(description: "Cold window restored")
                AppEventQueue.wait(for: .tabRestoration(manager.windowUUID)) { restored.fulfill() }
                manager.restoreTabs()
                await fulfillment(of: [restored], timeout: 10)
            }

            XCTAssertFalse(sourceManager.tabs.contains { $0.tabUUID == original.id.uuidString })
            let current = try XCTUnwrap(destinationManager.tabs.first { $0.tabUUID == original.id.uuidString })
            XCTAssertEqual(current.url?.absoluteString, updated.siteUrl)
            XCTAssertEqual(current.lastTitle, updated.title)
            XCTAssertEqual(groups.activeWindow(for: group.id), groupsEnabled ? destinationID : nil)
            let currentData = destinationManager.tabDataForWindowMerge()
            await destinationStore.saveWindowData(window: WindowData(id: destinationID,
                                                                     activeTabId: original.id,
                                                                     tabData: currentData), forced: true)
            destinationManager.prepareForWindowClose()
            if groupsEnabled {
                let third = createSubject(windowUUID: UUID(),
                                          groupManager: groups,
                                          tabDataStore: DefaultTabDataStore(fileManager: restartedFiles))
                _ = try await third.openTabGroup(group.id)
                XCTAssertEqual(third.tabs.first?.url?.absoluteString, updated.siteUrl)
                XCTAssertEqual(third.tabs.first?.tabUUID, original.id.uuidString)
                third.prepareForWindowClose()
            }
            sourceManager.prepareForWindowClose()
            for tab in sourceManager.tabs + destinationManager.tabs { await tab.close() }
            try await groups.savePendingChanges()
        }
    }

    @MainActor
    func testWindowMergeWithFeatureDisabledPreservesPreviouslyVersionedTabs() async throws {
        let data = getMockTabData(count: 1)[0]
        let original = TabData(id: data.id,
                               title: data.title,
                               siteUrl: data.siteUrl,
                               faviconURL: data.faviconURL,
                               isPrivate: false,
                               lastUsedTime: data.lastUsedTime,
                               createdAtTime: data.createdAtTime,
                               temporaryDocumentSession: [:],
                               moveGeneration: 1)
        let files = ReopeningTabFileManager()
        addTeardownBlock { files.removeTestDirectory() }
        let sourceID = UUID()
        try files.writeWindowData(windowData: WindowData(id: sourceID, activeTabId: original.id, tabData: [original]),
                                  to: files.windowURL(sourceID))
        let sourceStore = DefaultTabDataStore(fileManager: files)
        let source = createSubject(windowUUID: sourceID, tabDataStore: sourceStore, isTabGroupsEnabled: false)
        let restored = expectation(description: "Versioned tabs restored with the feature disabled")
        AppEventQueue.wait(for: .tabRestoration(sourceID)) { restored.fulfill() }
        source.restoreTabs()
        await fulfillment(of: [restored], timeout: 10)
        let destinationID = UUID()
        let destinationStore = DefaultTabDataStore(fileManager: files)
        let destination = createSubject(windowUUID: destinationID,
                                        tabDataStore: destinationStore,
                                        isTabGroupsEnabled: false)

        let sourceSaved = expectation(description: "Source window saved")
        let sourcePath = files.windowURL(sourceID)
        files.onWriteWindowData = { _, url in
            guard url == sourcePath else { return }
            files.onWriteWindowData = nil
            sourceSaved.fulfill()
        }
        defer { files.onWriteWindowData = nil }

        destination.addTabs(fromWindowMergeData: source.tabDataForWindowMerge())
        source.discardTabsMovedToAnotherWindow()
        await destinationStore.saveWindowData(window: WindowData(id: destinationID,
                                                                 activeTabId: original.id,
                                                                 tabData: destination.tabDataForWindowMerge()), forced: true)
        let saved = await destinationStore.fetchWindowData(uuid: destinationID)
        await fulfillment(of: [sourceSaved], timeout: 5)
        let savedSource = await sourceStore.fetchWindowData(uuid: sourceID)
        let restartedFiles = try files.copyToFreshProfile()
        addTeardownBlock { restartedFiles.removeTestDirectory() }
        let restartedStore = DefaultTabDataStore(fileManager: restartedFiles)
        let coldSource = await restartedStore.fetchWindowData(uuid: sourceID)
        let coldDestination = await restartedStore.fetchWindowData(uuid: destinationID)

        XCTAssertNil(source.tabGroupManager)
        XCTAssertNil(destination.tabGroupManager)
        XCTAssertTrue(source.tabs.isEmpty)
        XCTAssertEqual(destination.tabs.map(\.tabUUID), [original.id.uuidString])
        XCTAssertEqual(savedSource?.tabData, [])
        XCTAssertEqual(saved?.tabData.map(\.id), [original.id])
        XCTAssertEqual(saved?.tabData.first?.moveGeneration, 2)
        XCTAssertEqual(coldSource?.tabData, [])
        XCTAssertEqual(coldDestination?.tabData.map(\.id), [original.id])
        XCTAssertEqual(coldDestination?.tabData.first?.moveGeneration, 2)
        XCTAssertEqual(coldDestination?.tabData.first?.siteUrl, original.siteUrl)
        XCTAssertEqual(coldDestination?.tabData.first?.title, original.title)
        XCTAssertEqual(coldDestination?.tabData, saved?.tabData)
        for tab in source.tabs + destination.tabs { await tab.close() }
    }

    @MainActor
    func testBothRestorePathsKeepReadableTabsWhenAnotherWindowIsUnreadable() async throws {
        for (usesTabRestorer, enabled) in [(false, false), (true, false), (false, true), (true, true)] {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let files = ReopeningTabFileManager()
            addTeardownBlock { files.removeTestDirectory() }
            let data = getMockTabData(count: 2)
            let windowID = UUID()
            try files.writeWindowData(windowData: WindowData(id: windowID, activeTabId: data[0].id, tabData: data),
                                      to: files.windowURL(windowID))
            try Data("unreadable".utf8).write(to: files.windowURL(UUID()))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: windowID,
                                        groupManager: groups,
                                        tabDataStore: DefaultTabDataStore(fileManager: files),
                                        isTabGroupsEnabled: enabled)
            let restored = expectation(description: "Readable window restored")
            AppEventQueue.wait(for: .tabRestoration(windowID)) { restored.fulfill() }

            subject.restoreTabs()
            await fulfillment(of: [restored], timeout: 10)

            XCTAssertEqual(subject.tabs.map(\.tabUUID), data.map { $0.id.uuidString })
            XCTAssertEqual(subject.selectedTab?.tabUUID, data[0].id.uuidString)
            for tab in subject.tabs { await tab.close() }
            try await groups.savePendingChanges()
        }
    }

    @MainActor
    func testVersionedMergeAndCloseInTheSameTurnPersistsInOrderWithTheFeatureDisabled() async throws {
        let data = getMockTabData(count: 1)[0]
        let original = TabData(id: data.id,
                               title: data.title,
                               siteUrl: data.siteUrl,
                               faviconURL: nil,
                               isPrivate: false,
                               lastUsedTime: data.lastUsedTime,
                               createdAtTime: data.createdAtTime,
                               temporaryDocumentSession: [:],
                               moveGeneration: 1)
        let files = ReopeningTabFileManager()
        addTeardownBlock { files.removeTestDirectory() }
        defer { files.onWriteWindowData = nil }
        let sourceID = UUID()
        try files.writeWindowData(windowData: WindowData(id: sourceID, activeTabId: original.id, tabData: [original]),
                                  to: files.windowURL(sourceID))
        let sourceStore = DefaultTabDataStore(fileManager: files)
        let source = createSubject(windowUUID: sourceID, tabDataStore: sourceStore, isTabGroupsEnabled: false)
        let restored = expectation(description: "Source restored")
        AppEventQueue.wait(for: .tabRestoration(sourceID)) { restored.fulfill() }
        source.restoreTabs()
        await fulfillment(of: [restored], timeout: 10)
        let destinationID = UUID()
        let destinationStore = DefaultTabDataStore(fileManager: files)
        let destination = createSubject(windowUUID: destinationID,
                                        tabDataStore: destinationStore,
                                        isTabGroupsEnabled: false)
        _ = destination.addTab(zombie: true)
        destination.tabRestoreHasFinished = true
        let moved = expectation(description: "Transferred snapshot committed first")
        let closed = expectation(description: "Closed snapshot committed afterwards")
        files.onWriteWindowData = { window, url in
            guard url == files.windowURL(destinationID) else { return }
            if window.tabData.contains(where: { $0.id == original.id }) {
                moved.fulfill()
            } else {
                closed.fulfill()
            }
        }

        destination.addTabs(fromWindowMergeData: source.tabDataForWindowMerge())
        source.discardTabsMovedToAnotherWindow()
        destination.removeTab(original.id.uuidString)
        await fulfillment(of: [moved, closed], timeout: 10, enforceOrder: true)
        files.onWriteWindowData = nil
        let persisted = await destinationStore.fetchWindowData(uuid: destinationID)

        XCTAssertFalse(persisted?.tabData.contains { $0.id == original.id } == true)
        XCTAssertEqual(destination.tabs.count, 1)
        XCTAssertNil(destination.tabGroupManager)
        for tab in destination.tabs { await tab.close() }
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
        XCTAssertEqual(mockTabStore.preparedMergeTabIDs, [try XCTUnwrap(UUID(uuidString: tab.tabUUID))])
        XCTAssertEqual(mockTabStore.preparedMergeWindowUUID, target.windowUUID)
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
    func testOpeningDuringBothRestorePathsDoesNotOverwriteUnrestoredTabs() async throws {
        for flag in [false, true] {
            setIsDeeplinkOptimizationRefactorEnabled(flag)
            let data = getMockTabData(count: 2)
            let group = TabGroup(title: "Stored", tabIDs: [data[0].id.uuidString])
            await mockGroupStorage.setSnapshot(TabGroupSnapshot(groups: [group]))
            let groups = TabGroupManager(storage: mockGroupStorage)
            let subject = createSubject(windowUUID: UUID(), groupManager: groups)
            mockTabStore.fetchTabWindowData = WindowData(id: subject.windowUUID, activeTabId: data[0].id, tabData: data)
            mockTabStore.resetMockTabWindowUUIDs()
            mockTabStore.injectMockTabWindowUUID(subject.windowUUID)
            let fetching = expectation(description: "Fetching window data")
            let completed = expectation(description: "Restored")
            AppEventQueue.wait(for: .tabRestoration(subject.windowUUID)) { completed.fulfill() }
            mockTabStore.suspendFetch = true
            mockTabStore.onFetch = { fetching.fulfill() }
            subject.restoreTabs()
            await fulfillment(of: [fetching], timeout: 10)

            do {
                _ = try await subject.openTabGroup(group.id)
                XCTFail("The requesting window must finish restoring before transferring records")
            } catch {
                guard case TabGroupManager.GroupError.tabsNotLoaded = error else {
                    return XCTFail("Unexpected error: \(error)")
                }
            }
            XCTAssertTrue(subject.tabs.isEmpty)
            XCTAssertEqual(mockTabStore.moveTabsCalledCount, 0)
            XCTAssertEqual(mockTabStore.fetchTabWindowData?.tabData.map(\.id), data.map(\.id))
            mockTabStore.resumeFetch()
            await fulfillment(of: [completed], timeout: 10)
            _ = try await subject.openTabGroup(group.id)

            XCTAssertEqual(subject.tabs.map(\.tabUUID), data.map { $0.id.uuidString })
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
        subject.addTabs(fromWindowMergeData: [])
        XCTAssertNil(mockTabStore.preparedMergeWindowUUID)
        XCTAssertTrue(mockTabStore.preparedMergeTabIDs.isEmpty)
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

    @MainActor
    func testReopeningAfterParentInsertionPreservesDisplayedOrder() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let source = createSubject(groupManager: groups)
        try await groups.restore()
        let group = try groups.createGroup(title: "Work")
        let first = source.addTab(zombie: true, groupID: group)
        let last = source.addTab(zombie: true, groupID: group)
        let inserted = source.addTab(afterTab: first, zombie: true, groupID: group)
        let expectedOrder = [first.tabUUID, inserted.tabUUID, last.tabUUID]
        XCTAssertEqual(source.normalTabs.map(\.tabUUID), expectedOrder)
        let data = source.tabDataForWindowMerge()
        mockTabStore.windowDataByUUID[source.windowUUID] = WindowData(id: source.windowUUID,
                                                                      activeTabId: data[0].id,
                                                                      tabData: data)
        source.prepareForWindowClose()
        let target = createSubject(windowUUID: UUID(), groupManager: groups)

        _ = try await target.openTabGroup(group)

        XCTAssertEqual(target.normalTabs.map(\.tabUUID), expectedOrder)
        try await groups.savePendingChanges()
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

private final class ReopeningTabFileManager: TabFileManager, @unchecked Sendable {
    private let directory: URL
    private let lock = NSLock()
    private var failures = Set<URL>()
    private var writeObserver: (@Sendable (WindowData, URL) -> Void)?

    var onWriteWindowData: (@Sendable (WindowData, URL) -> Void)? {
        get { lock.withLock { writeObserver } }
        set { lock.withLock { writeObserver = newValue } }
    }

    var failingWriteURLs: Set<URL> {
        get { lock.withLock { failures } }
        set { lock.withLock { failures = newValue } }
    }

    init(directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)) {
        self.directory = directory
    }

    func windowURL(_ id: UUID, isBackup: Bool = false) -> URL {
        directory.appendingPathComponent(isBackup ? "backup" : "primary").appendingPathComponent("window-\(id.uuidString)")
    }

    func copyToFreshProfile() throws -> ReopeningTabFileManager {
        let copy = ReopeningTabFileManager()
        try FileManager.default.copyItem(at: directory, to: copy.directory)
        return copy
    }

    func removeTestDirectory() { try? FileManager.default.removeItem(at: directory) }
    func tabSessionDataDirectory() -> URL? { directory.appendingPathComponent("session") }
    func windowDataDirectory(isBackup: Bool) -> URL? { directory.appendingPathComponent(isBackup ? "backup" : "primary") }
    func fileExists(atPath pathURL: URL) -> Bool { FileManager.default.fileExists(atPath: pathURL.path) }
    func createDirectoryAtPath(path: URL) {
        try? FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    }
    func removeFileAt(path: URL) { try? FileManager.default.removeItem(at: path) }
    func removeAllFilesAt(directory: URL) { try? FileManager.default.removeItem(at: directory) }

    func contentsOfDirectory(at path: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil)) ?? []
    }

    func copyItem(at sourceURL: URL, to destinationURL: URL) throws {
        try? FileManager.default.removeItem(at: destinationURL)
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
    }

    func getWindowDataFromPath(path: URL) throws -> WindowData? {
        try JSONDecoder().decode(WindowData.self, from: Data(contentsOf: path))
    }

    func writeWindowData(windowData: WindowData, to url: URL) throws {
        if failingWriteURLs.contains(url) { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(windowData).write(to: url, options: .atomic)
        onWriteWindowData?(windowData, url)
    }
}
