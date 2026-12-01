// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import TestKit
@testable import TabDataStore

final class TabDataStoreTests: XCTestCase, @unchecked Sendable {
    private var mockFileManager: MockTabFileManager!
    private let sleepTime: UInt64 = 1 * NSEC_PER_SEC
    private let defaultTestTabWindowUUID = UUID(uuidString: "E3FF60DA-D1E7-407B-AA3B-130D48B3909D")!

    override func setUp() {
        super.setUp()
        mockFileManager = MockTabFileManager()
    }

    override func tearDown() {
        mockFileManager = nil
        super.tearDown()
    }

    // MARK: - Saving Data
    @MainActor
    func testSaveWindowData_noWindowDataDirectory_returns() async throws {
        let windowData = createMockWindow(uuid: defaultTestTabWindowUUID)
        let subject = createSubject()

        await subject.saveWindowData(window: windowData, forced: false)
        try await Task.sleep(nanoseconds: sleepTime)

        XCTAssertEqual(mockFileManager.windowDataDirectoryCalledCount, 1)
        XCTAssertEqual(mockFileManager.fileExistsCalledCount, 0)
        XCTAssertEqual(mockFileManager.createDirectoryAtPathCalledCount, 0)
        XCTAssertEqual(mockFileManager.copyItemCalledCount, 0)
        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 0)
    }

    @MainActor
    func testSaveWindowData_createsDirectory_notForced() async throws {
        let subject = createSubject()
        let windowData = createMockWindow(uuid: defaultTestTabWindowUUID)
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory")
        mockFileManager.pathContents = []
        mockFileManager.windowData = windowData
        mockFileManager.fileExists = false

        await subject.saveWindowData(window: windowData, forced: false)
        try await Task.sleep(nanoseconds: sleepTime)

        XCTAssertEqual(mockFileManager.fileExistsCalledCount, 2)
        XCTAssertEqual(mockFileManager.createDirectoryAtPathCalledCount, 1)
        XCTAssertEqual(mockFileManager.copyItemCalledCount, 0)
        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 1)
    }

    @MainActor
    func testSaveWindowDataWithBackup_doesntCreateDirectory_notForced() async throws {
        let subject = createSubject()
        let windowData = createMockWindow(uuid: defaultTestTabWindowUUID)
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory1")
        mockFileManager.backupDirectoryURL = URL(string: "some/directory2")
        mockFileManager.pathContents = []
        mockFileManager.windowData = windowData
        mockFileManager.fileExists = true

        await subject.saveWindowData(window: windowData, forced: false)
        try await Task.sleep(nanoseconds: sleepTime)

        XCTAssertEqual(mockFileManager.fileExistsCalledCount, 3)
        XCTAssertEqual(mockFileManager.createDirectoryAtPathCalledCount, 0)
        XCTAssertEqual(mockFileManager.copyItemCalledCount, 1)
        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 1)
    }

    func testSaveWindowDataForceAndNotForcedMix() async throws {
        let subject = await createSubject()
        let windowData = createMockWindow(uuid: defaultTestTabWindowUUID)
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory1")
        mockFileManager.backupDirectoryURL = URL(string: "some/directory2")
        mockFileManager.pathContents = []
        mockFileManager.windowData = windowData
        mockFileManager.fileExists = true

        await subject.saveWindowData(window: windowData, forced: false)
        await subject.saveWindowData(window: windowData, forced: false)
        await subject.saveWindowData(window: windowData, forced: true)
        try await Task.sleep(nanoseconds: 3 * sleepTime)

        XCTAssertEqual(mockFileManager.fileExistsCalledCount, 5)
        XCTAssertEqual(mockFileManager.createDirectoryAtPathCalledCount, 0)
        XCTAssertEqual(mockFileManager.copyItemCalledCount, 1)
        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 2)
    }

    // MARK: - Fetching Data
    @MainActor
    func testFetchWindowData_withoutDirectory_returnEmpty() async throws {
        let subject = createSubject()

        let fetchedWindowData = await subject.fetchWindowData(uuid: defaultTestTabWindowUUID)

        // We expect two calls to windowDataDirectory since fetchWindowData
        // will check first for the primary WindowData (for a given UUID)
        // and then also check the backup URL location.
        XCTAssertEqual(mockFileManager.windowDataDirectoryCalledCount, 2)
        XCTAssertEqual(mockFileManager.getWindowDataFromPathCalledCount, 0)
        XCTAssertNil(fetchedWindowData)
    }

    @MainActor
    func testFetchWindowData_withoutWindowDataAndBackupURL_returnEmpty() async throws {
        let subject = createSubject()
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory")

        let fetchedWindowData = await subject.fetchWindowData(uuid: defaultTestTabWindowUUID)

        XCTAssertEqual(mockFileManager.windowDataDirectoryCalledCount, 2)
        XCTAssertEqual(mockFileManager.getWindowDataFromPathCalledCount, 0)
        XCTAssertNil(fetchedWindowData)
    }

    @MainActor
    func testFetchWindowData_withoutWindowDataEmptyData_useBackupReturnEmpty() async throws {
        let subject = createSubject()
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory")
        mockFileManager.backupDirectoryURL = URL(string: "some/directory")

        let fetchedWindowData = await subject.fetchWindowData(uuid: defaultTestTabWindowUUID)

        XCTAssertEqual(mockFileManager.windowDataDirectoryCalledCount, 2)
        XCTAssertEqual(mockFileManager.getWindowDataFromPathCalledCount, 0)
        XCTAssertNil(fetchedWindowData)
    }

    @MainActor
    func testFetchWindowData_withWindowData_returnFetchedWindow() async throws {
        let subject = createSubject()
        let windowData = createMockWindow(uuid: defaultTestTabWindowUUID)
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory")
        mockFileManager.pathContents = [URL(string: "some/directory")!]
        mockFileManager.fileExists = true
        mockFileManager.windowData = windowData

        let fetchedWindowData = await subject.fetchWindowData(uuid: defaultTestTabWindowUUID)

        XCTAssertEqual(mockFileManager.getWindowDataFromPathCalledCount, 1)
        XCTAssertEqual(fetchedWindowData?.id, windowData.id)
    }

    // MARK: - Fetching and Saving Data
    @MainActor
    func testPreserveBeforeRestore() async throws {
        let subject = createSubject()
        let windowData = createMockWindow(uuid: defaultTestTabWindowUUID)
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory1")
        mockFileManager.backupDirectoryURL = URL(string: "some/directory2")
        mockFileManager.pathContents = [URL(string: "some/directory")!]
        mockFileManager.fileExists = true

        await subject.saveWindowData(window: windowData, forced: false) // preserve
        try await Task.sleep(nanoseconds: sleepTime)
        let fetchedWindowData = await subject.fetchWindowData(uuid: defaultTestTabWindowUUID) // restore
        try await Task.sleep(nanoseconds: sleepTime)

        XCTAssertEqual(fetchedWindowData?.id, windowData.id)
        XCTAssertEqual(fetchedWindowData?.tabData.count, windowData.tabData.count)
    }

    @MainActor
    func testRestoreBeforePreserve() async throws {
        let subject = createSubject()
        let windowData = createMockWindow(uuid: defaultTestTabWindowUUID)
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory1")
        mockFileManager.backupDirectoryURL = URL(string: "some/directory2")
        mockFileManager.pathContents = [URL(string: "some/directory")!]
        mockFileManager.fileExists = true

        let fetchedWindowData = await subject.fetchWindowData(uuid: defaultTestTabWindowUUID) // restore
        await subject.saveWindowData(window: windowData, forced: false) // preserve
        try await Task.sleep(nanoseconds: sleepTime)

        XCTAssertNil(fetchedWindowData)
    }

    @MainActor
    func testSavingTwiceReturnsMostRecentData() async throws {
        let subject = createSubject()
        let windowData1 = createMockWindow(uuid: defaultTestTabWindowUUID)
        let windowData2 = createMockWindow(uuid: UUID(uuidString: "ABFF60DA-D1E7-407B-AA3B-130D48B31012")!)
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory1")
        mockFileManager.backupDirectoryURL = URL(string: "some/directory2")
        mockFileManager.pathContents = [URL(string: "some/directory")!]
        mockFileManager.fileExists = true

        await subject.saveWindowData(window: windowData1, forced: false) // preserve
        await subject.saveWindowData(window: windowData2, forced: false) // preserve
        try await Task.sleep(nanoseconds: sleepTime)

        let fetchedWindowData = await subject.fetchWindowData(uuid: defaultTestTabWindowUUID) // restore
        try await Task.sleep(nanoseconds: sleepTime)

        XCTAssertEqual(fetchedWindowData?.id, windowData2.id)
        XCTAssertEqual(fetchedWindowData?.tabData.count, windowData2.tabData.count)
    }

    // MARK: - Clearing Data
    @MainActor
    func testClearAllTabData() async throws {
        let subject = createSubject()
        mockFileManager.primaryDirectoryURL = URL(string: "some/directory1")
        mockFileManager.backupDirectoryURL = URL(string: "some/directory2")
        await subject.clearAllWindowsData()
        XCTAssertEqual(mockFileManager.removeAllFilesAtCalledCount, 2)
    }

    @MainActor
    func testRemoveTabs_updatesPrimaryAndBackupAndPreservesUnrelatedWindows() async throws {
        let tabs = Array(createMockTabs().prefix(3))
        let window = WindowData(id: defaultTestTabWindowUUID, activeTabId: tabs[1].id, tabData: tabs)
        let paths = configureSavedWindow(window)
        let backup = WindowData(id: window.id, activeTabId: tabs[2].id, tabData: [tabs[0], tabs[2]])
        mockFileManager.windowDataByPath?[paths.backup] = backup
        let unrelated = createMockWindow(uuid: UUID())
        let unrelatedURL = paths.primary.deletingLastPathComponent()
            .appendingPathComponent("window-\(unrelated.id.uuidString)")
        mockFileManager.windowDataByPath?[unrelatedURL] = unrelated
        mockFileManager.directoryContents?[unrelatedURL.deletingLastPathComponent()]?.append(unrelatedURL)
        let subject = createSubject()

        try await subject.removeTabs(withIDs: [tabs[0].id])

        let expectedPrimary = WindowData(id: window.id, activeTabId: tabs[1].id, tabData: [tabs[1], tabs[2]])
        let expectedBackup = WindowData(id: window.id, activeTabId: tabs[2].id, tabData: [tabs[2]])
        try assertSavedWindow(at: paths.primary, equals: expectedPrimary)
        try assertSavedWindow(at: paths.backup, equals: expectedBackup)
        try assertSavedWindow(at: unrelatedURL, equals: unrelated)
        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 2)
    }

    @MainActor
    func testRemoveTabs_selectsSurvivingTabWhenSelectedTabIsRemoved() async throws {
        let tabs = Array(createMockTabs().prefix(2))
        let window = WindowData(id: defaultTestTabWindowUUID, activeTabId: tabs[0].id, tabData: tabs)
        let paths = configureSavedWindow(window)
        let subject = createSubject()

        try await subject.removeTabs(withIDs: [tabs[0].id])

        let expected = WindowData(id: window.id, activeTabId: tabs[1].id, tabData: [tabs[1]])
        try assertSavedWindow(at: paths.primary, equals: expected)
        try assertSavedWindow(at: paths.backup, equals: expected)
    }

    @MainActor
    func testRemoveTabs_removingAllTabsKeepsEmptyWindow() async throws {
        let window = createMockWindow(uuid: defaultTestTabWindowUUID)
        let paths = configureSavedWindow(window)
        let subject = createSubject()

        try await subject.removeTabs(withIDs: Set(window.tabData.map(\.id)))

        let expected = WindowData(id: window.id, activeTabId: window.activeTabId, tabData: [])
        try assertSavedWindow(at: paths.primary, equals: expected)
        try assertSavedWindow(at: paths.backup, equals: expected)
    }

    @MainActor
    func testRemoveTabs_unreadableBackupDoesNotRewritePrimary() async throws {
        let window = createMockWindow(uuid: defaultTestTabWindowUUID)
        let paths = configureSavedWindow(window)
        mockFileManager.windowDataByPath?[paths.backup] = nil
        let subject = createSubject()

        do {
            try await subject.removeTabs(withIDs: [window.tabData[0].id])
            XCTFail("Expected an unreadable saved window to stop deletion")
        } catch {
            XCTAssertTrue(error is DefaultTabDataStore.TabDataError)
        }

        try assertSavedWindow(at: paths.primary, equals: window)
        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 0)
    }

    @MainActor
    func testRemoveTabs_propagatesReadFailureWithoutWriting() async throws {
        let window = createMockWindow(uuid: defaultTestTabWindowUUID)
        configureSavedWindow(window)
        mockFileManager.readError = TestError.failed
        let subject = createSubject()

        do {
            try await subject.removeTabs(withIDs: [window.tabData[0].id])
            XCTFail("Expected the read failure")
        } catch {
            XCTAssertTrue(error is TestError)
        }

        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 0)
    }

    @MainActor
    func testRemoveTabs_propagatesWriteFailureAndDoesNotSuppressLaterSaves() async throws {
        let window = createMockWindow(uuid: defaultTestTabWindowUUID)
        let paths = configureSavedWindow(window)
        mockFileManager.writeError = TestError.failed
        let subject = createSubject()

        do {
            try await subject.removeTabs(withIDs: [window.tabData[0].id])
            XCTFail("Expected the write failure")
        } catch {
            XCTAssertTrue(error is TestError)
        }

        mockFileManager.writeError = nil
        await subject.saveWindowData(window: window, forced: true)
        try assertSavedWindow(at: paths.primary, equals: window)
    }

    @MainActor
    func testRemoveTabs_pendingAndLaterSavesDoNotRestoreRemovedTabs() async throws {
        let tabs = Array(createMockTabs().prefix(2))
        let window = WindowData(id: defaultTestTabWindowUUID, activeTabId: tabs[1].id, tabData: tabs)
        let paths = configureSavedWindow(window)
        let subject = createSubject(throttleTime: NSEC_PER_SEC)
        await subject.saveWindowData(window: window, forced: false)

        try await subject.removeTabs(withIDs: [tabs[0].id])
        let saved = expectation(description: "Pending window save")
        mockFileManager.onWriteWindowData = { _, _ in saved.fulfill() }
        await fulfillment(of: [saved], timeout: 5)
        mockFileManager.onWriteWindowData = nil

        let expected = WindowData(id: window.id, activeTabId: tabs[1].id, tabData: [tabs[1]])
        try assertSavedWindow(at: paths.primary, equals: expected)
        try assertSavedWindow(at: paths.backup, equals: expected)
        await subject.saveWindowData(window: window, forced: true)
        try assertSavedWindow(at: paths.primary, equals: expected)
    }

    @MainActor
    func testRemoveTabs_anotherStoresPendingSaveDoesNotRestoreRemovedTabs() async throws {
        let tabs = Array(createMockTabs().prefix(2))
        let window = WindowData(id: defaultTestTabWindowUUID, activeTabId: tabs[1].id, tabData: tabs)
        let paths = configureSavedWindow(window)
        let pendingWriter = createSubject(throttleTime: NSEC_PER_SEC)
        let subject = createSubject()
        await pendingWriter.saveWindowData(window: window, forced: false)

        try await subject.removeTabs(withIDs: [tabs[0].id])
        let saved = expectation(description: "Another store's pending save")
        mockFileManager.onWriteWindowData = { _, _ in saved.fulfill() }
        await fulfillment(of: [saved], timeout: 5)
        mockFileManager.onWriteWindowData = nil

        let expected = WindowData(id: window.id, activeTabId: tabs[1].id, tabData: [tabs[1]])
        try assertSavedWindow(at: paths.primary, equals: expected)
        try assertSavedWindow(at: paths.backup, equals: expected)
        await pendingWriter.saveWindowData(window: window, forced: true)
        try assertSavedWindow(at: paths.primary, equals: expected)
    }

    @MainActor
    func testRemoveWindowData_duringAnotherStoresTabRemovalDoesNotRecreateWindow() async throws {
        let tabs = Array(createMockTabs().prefix(2))
        let window = WindowData(id: defaultTestTabWindowUUID, activeTabId: tabs[1].id, tabData: tabs)
        let paths = configureSavedWindow(window)
        let subject = createSubject()
        let windowRemover = createSubject()
        let snapshotRead = expectation(description: "Tab removal captured the source window")
        let resumeRead = DispatchSemaphore(value: 0)
        defer { resumeRead.signal() }
        mockFileManager.onReadWindowData = { url in
            guard url == paths.primary else { return }
            snapshotRead.fulfill()
            XCTAssertEqual(resumeRead.wait(timeout: .now() + 10), .success)
        }
        let tabRemoval = Task { try await subject.removeTabs(withIDs: [tabs[0].id]) }
        await fulfillment(of: [snapshotRead], timeout: 5)
        let removalRequested = expectation(description: "Another store requested window removal")
        let removedWhileReading = expectation(description: "Window removal must wait for tab removal")
        removedWhileReading.isInverted = true
        mockFileManager.onWindowDataDirectory = { removalRequested.fulfill() }
        mockFileManager.onRemoveFileAt = { _ in removedWhileReading.fulfill() }

        let windowRemoval = Task { await windowRemover.removeWindowData(forUUIDs: [window.id]) }
        await fulfillment(of: [removalRequested], timeout: 5)
        await fulfillment(of: [removedWhileReading], timeout: 0.1)
        mockFileManager.onRemoveFileAt = nil
        resumeRead.signal()
        try await tabRemoval.value
        await windowRemoval.value

        XCTAssertNil(mockFileManager.windowDataByPath?[paths.primary])
        XCTAssertEqual(mockFileManager.removeFileAtPathCalledCount, 1)
    }

    @MainActor
    func testFetchSavedTabIDs_readsAllWindowsAndBackupsWithoutDuplicates() async throws {
        let window = createMockWindow(uuid: UUID())
        let paths = configureSavedWindow(window)
        let backupOnlyTab = createMockTabs()[0]
        mockFileManager.windowDataByPath?[paths.backup] = WindowData(id: window.id,
                                                                     activeTabId: backupOnlyTab.id,
                                                                     tabData: [backupOnlyTab])
        let subject = createSubject()

        let tabIDs = try await subject.fetchSavedTabIDs()

        XCTAssertEqual(tabIDs, Set(window.tabData.map(\.id) + [backupOnlyTab.id]))
    }

    @MainActor
    func testFetchSavedTabIDs_withAnUnreadableWindowDoesNotReturnAnIncompleteInventory() async throws {
        let window = createMockWindow(uuid: UUID())
        let paths = configureSavedWindow(window)
        mockFileManager.windowDataByPath?[paths.backup] = nil
        let subject = createSubject()

        do {
            _ = try await subject.fetchSavedTabIDs()
            XCTFail("An incomplete inventory cannot remove durable membership")
        } catch {
            XCTAssertTrue(error is DefaultTabDataStore.TabDataError)
        }
    }

    @MainActor
    func testMoveTabs_preservesRecordsAndRemovesSourceAndBackupMembership() async throws {
        let tabs = Array(createMockTabs().prefix(3))
        let source = WindowData(id: UUID(), activeTabId: tabs[0].id, tabData: tabs)
        let paths = configureSavedWindow(source)
        let destination = WindowData(id: UUID(), activeTabId: tabs[2].id, tabData: [tabs[2]])
        let subject = createSubject()

        let moved = try await subject.moveTabs(withIDs: [tabs[1].id, tabs[0].id], to: destination)

        XCTAssertEqual(moved.tabs.map(\.id), [tabs[1].id, tabs[0].id])
        let expectedSource = WindowData(id: source.id, activeTabId: tabs[2].id, tabData: [tabs[2]])
        try assertSavedWindow(at: paths.primary, equals: expectedSource)
        try assertSavedWindow(at: paths.backup, equals: expectedSource)
        let expectedMoved = [tabs[1], tabs[0]].map { $0.withMoveGeneration(1) }
        let expectedDestination = WindowData(id: destination.id,
                                             activeTabId: tabs[2].id,
                                             tabData: [tabs[2]] + expectedMoved)
        let filename = "window-\(destination.id.uuidString)"
        try assertSavedWindow(at: paths.primary.deletingLastPathComponent().appendingPathComponent(filename),
                              equals: expectedDestination)
        try assertSavedWindow(at: paths.backup.deletingLastPathComponent().appendingPathComponent(filename),
                              equals: expectedDestination)
    }

    @MainActor
    func testMoveTabs_anotherStoresInFlightSourceSaveCannotRecreateMovedMembers() async throws {
        let tabs = Array(createMockTabs().prefix(2))
        let source = WindowData(id: UUID(), activeTabId: tabs[0].id, tabData: tabs)
        let paths = configureSavedWindow(source)
        let sourceWriter = createSubject()
        let subject = createSubject()
        let destination = WindowData(id: UUID(), activeTabId: tabs[0].id, tabData: [])
        let saving = expectation(description: "Source writer entered before the move")
        let resumeSave = DispatchSemaphore(value: 0)
        defer { resumeSave.signal() }
        let fileManager = try XCTUnwrap(mockFileManager)
        fileManager.onWindowDataDirectory = {
            fileManager.onWindowDataDirectory = nil
            saving.fulfill()
            XCTAssertEqual(resumeSave.wait(timeout: .now() + 10), .success)
        }
        let staleSave = Task { await sourceWriter.saveWindowData(window: source, forced: true) }
        await fulfillment(of: [saving], timeout: 5)

        _ = try await subject.moveTabs(withIDs: [tabs[0].id], to: destination)
        resumeSave.signal()
        await staleSave.value
        await subject.saveWindowData(window: WindowData(id: destination.id,
                                                        activeTabId: tabs[0].id,
                                                        tabData: [tabs[0]]), forced: true)

        try assertSavedWindow(at: paths.primary,
                              equals: WindowData(id: source.id, activeTabId: tabs[1].id, tabData: [tabs[1]]))
        let destinationURL = paths.primary.deletingLastPathComponent()
            .appendingPathComponent("window-\(destination.id.uuidString)")
        XCTAssertEqual(mockFileManager.windowDataByPath?[destinationURL]?.tabData.map(\.id), [tabs[0].id])
    }

    @MainActor
    func testMoveTabs_thenCombiningWindowsAllowsTheNewDestinationToSaveTransferredTabs() async throws {
        let tab = createMockTabs()[0]
        let source = WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab])
        let paths = configureSavedWindow(source)
        let subject = createSubject()
        let reopenedWindow = WindowData(id: UUID(), activeTabId: tab.id, tabData: [])
        let moved = try await subject.moveTabs(withIDs: [tab.id], to: reopenedWindow)
        let mergedWindow = WindowData(id: UUID(), activeTabId: tab.id, tabData: moved.tabs)

        subject.prepareForWindowMerge(tabIDs: [tab.id], to: mergedWindow.id)
        await subject.saveWindowData(window: mergedWindow, forced: true)
        let staleWriter = createSubject()
        await staleWriter.saveWindowData(window: WindowData(id: reopenedWindow.id,
                                                            activeTabId: tab.id,
                                                            tabData: moved.tabs), forced: true)

        let directory = paths.primary.deletingLastPathComponent()
        let mergedURL = directory.appendingPathComponent("window-\(mergedWindow.id.uuidString)")
        let reopenedURL = directory.appendingPathComponent("window-\(reopenedWindow.id.uuidString)")
        XCTAssertEqual(mockFileManager.windowDataByPath?[mergedURL]?.tabData.map(\.id), [tab.id])
        XCTAssertTrue(mockFileManager.windowDataByPath?[reopenedURL]?.tabData.isEmpty == true)
    }

    @MainActor
    func testMoveTabs_missingRecordDoesNotModifySavedWindows() async throws {
        let source = createMockWindow(uuid: UUID())
        let paths = configureSavedWindow(source)
        let subject = createSubject()
        let destination = WindowData(id: UUID(), activeTabId: source.activeTabId, tabData: [])

        do {
            _ = try await subject.moveTabs(withIDs: [source.activeTabId, UUID()], to: destination)
            XCTFail("Expected the incomplete group to remain closed")
        } catch {
            XCTAssertTrue(error is DefaultTabDataStore.TabDataError)
        }

        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 0)
        try assertSavedWindow(at: paths.primary, equals: source)
        try assertSavedWindow(at: paths.backup, equals: source)
    }

    @MainActor
    func testMoveTabs_unreadableWindowDoesNotModifySavedWindows() async throws {
        let source = createMockWindow(uuid: UUID())
        let paths = configureSavedWindow(source)
        mockFileManager.windowDataByPath?[paths.backup] = nil
        let subject = createSubject()
        let destination = WindowData(id: UUID(), activeTabId: source.activeTabId, tabData: [])

        do {
            _ = try await subject.moveTabs(withIDs: [source.activeTabId], to: destination)
            XCTFail("Expected the unreadable backup to remain untouched")
        } catch {
            XCTAssertTrue(error is DefaultTabDataStore.TabDataError)
        }

        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 0)
        try assertSavedWindow(at: paths.primary, equals: source)
    }

    @MainActor
    func testMoveTabs_cleanupFailureKeepsDestinationRecordsAndCanBeRetriedWithoutDuplicates() async throws {
        let tabs = Array(createMockTabs().prefix(2))
        let source = WindowData(id: UUID(), activeTabId: tabs[0].id, tabData: tabs)
        let paths = configureSavedWindow(source)
        let destination = WindowData(id: UUID(), activeTabId: tabs[0].id, tabData: [])
        let destinationURL = paths.primary.deletingLastPathComponent()
            .appendingPathComponent("window-\(destination.id.uuidString)")
        let backupURL = paths.backup.deletingLastPathComponent().appendingPathComponent(destinationURL.lastPathComponent)
        let subject = createSubject()
        let fileManager = try XCTUnwrap(mockFileManager)
        fileManager.onWriteWindowData = { _, url in
            if url == destinationURL { fileManager.writeError = TestError.failed }
        }

        let result = try await subject.moveTabs(withIDs: [tabs[0].id], to: destination)

        XCTAssertTrue(result.cleanupError is TestError)
        XCTAssertEqual(result.tabs.map(\.id), [tabs[0].id])
        XCTAssertEqual(fileManager.windowDataByPath?[destinationURL]?.tabData.map(\.id), [tabs[0].id])
        XCTAssertEqual(fileManager.windowDataByPath?[backupURL]?.tabData.map(\.id), [tabs[0].id])
        fileManager.onWriteWindowData = nil
        fileManager.writeError = nil
        let retry = try await subject.moveTabs(withIDs: [tabs[0].id], to: WindowData(id: destination.id,
                                                                                     activeTabId: tabs[0].id,
                                                                                     tabData: result.tabs))

        XCTAssertNil(retry.cleanupError)
        XCTAssertEqual(retry.tabs.map(\.id), [tabs[0].id])
        XCTAssertEqual(fileManager.windowDataByPath?[destinationURL]?.tabData.map(\.id), [tabs[0].id])
        XCTAssertEqual(fileManager.windowDataByPath?[paths.primary]?.tabData.map(\.id), [tabs[1].id])
        XCTAssertEqual(fileManager.windowDataByPath?[paths.backup]?.tabData.map(\.id), [tabs[1].id])
    }

    @MainActor
    func testMoveTabs_destinationWriteFailureLeavesSourceRecordsAvailable() async throws {
        let source = createMockWindow(uuid: UUID())
        let paths = configureSavedWindow(source)
        mockFileManager.writeError = TestError.failed
        let subject = createSubject()

        do {
            _ = try await subject.moveTabs(withIDs: [source.activeTabId],
                                           to: WindowData(id: UUID(), activeTabId: source.activeTabId, tabData: []))
            XCTFail("Expected the destination write to fail before source cleanup")
        } catch {
            XCTAssertTrue(error is TestError)
        }

        try assertSavedWindow(at: paths.primary, equals: source)
        try assertSavedWindow(at: paths.backup, equals: source)
    }

    @MainActor
    func testMoveTabs_privateMemberDoesNotModifySavedWindows() async throws {
        let member = TabData(id: UUID(),
                             title: nil,
                             siteUrl: "https://example.com",
                             faviconURL: nil,
                             isPrivate: true,
                             lastUsedTime: Date(),
                             createdAtTime: Date(),
                             temporaryDocumentSession: [:])
        let source = WindowData(id: UUID(), activeTabId: member.id, tabData: [member])
        let paths = configureSavedWindow(source)
        let subject = createSubject()

        do {
            _ = try await subject.moveTabs(withIDs: [member.id],
                                           to: WindowData(id: UUID(), activeTabId: member.id, tabData: []))
            XCTFail("Private content cannot be restored into a normal tab group")
        } catch {
            XCTAssertTrue(error is DefaultTabDataStore.TabDataError)
        }

        XCTAssertEqual(mockFileManager.writeWindowDataCalledCount, 0)
        try assertSavedWindow(at: paths.primary, equals: source)
    }

    @MainActor
    func testMoveTabs_deletedMembersCannotBeRestoredFromAStaleSnapshot() async throws {
        let source = createMockWindow(uuid: UUID())
        configureSavedWindow(source)
        let subject = createSubject()
        try await subject.removeTabs(withIDs: [source.activeTabId])

        do {
            _ = try await subject.moveTabs(withIDs: [source.activeTabId], to: source)
            XCTFail("Expected permanent deletion to win over a stale destination")
        } catch {
            XCTAssertTrue(error is DefaultTabDataStore.TabDataError)
        }
    }

    @MainActor
    func testMovedTab_afterCleanupFailureAndRestart_usesNewerRecordWithUnchangedLastUsedTime() async throws {
        let tab = createMockTabs()[0]
        let source = WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab])
        let paths = configureSavedWindow(source)
        let destinationID = UUID()
        let subject = createSubject()
        mockFileManager.failingWriteURLs = [paths.primary, paths.backup]
        let result = try await subject.moveTabs(withIDs: [tab.id],
                                                to: WindowData(id: destinationID, activeTabId: tab.id, tabData: []))
        XCTAssertNotNil(result.cleanupError)
        let updated = TabData(id: tab.id,
                              title: "Updated in background",
                              siteUrl: "https://example.com/new",
                              faviconURL: nil,
                              isPrivate: false,
                              lastUsedTime: tab.lastUsedTime,
                              createdAtTime: tab.createdAtTime,
                              temporaryDocumentSession: [:])
        await subject.saveWindowData(window: WindowData(id: destinationID, activeTabId: tab.id, tabData: [updated]), forced: true)
        try restartFileManager()
        let restarted = createSubject()

        let stale = await restarted.fetchWindowData(uuid: source.id)
        let fetched = await restarted.fetchWindowData(uuid: destinationID)
        let current = try XCTUnwrap(fetched)
        let moved = try await restarted.moveTabs(withIDs: [tab.id],
                                                 to: WindowData(id: UUID(), activeTabId: tab.id, tabData: []))

        XCTAssertTrue(stale?.tabData.isEmpty == true)
        XCTAssertEqual(current.tabData.first?.siteUrl, updated.siteUrl)
        XCTAssertEqual(current.tabData.first?.lastUsedTime, tab.lastUsedTime)
        XCTAssertEqual(current.tabData.first?.moveGeneration, 1)
        XCTAssertEqual(moved.tabs.first?.siteUrl, updated.siteUrl)
        XCTAssertEqual(moved.tabs.first?.moveGeneration, 2)
    }

    @MainActor
    func testVersionedPrimaryWinsOverItsOlderBackupDuringColdRestore() async throws {
        let tab = createMockTabs()[0]
        let current = TabData(id: tab.id,
                              title: "Updated",
                              siteUrl: "https://example.com/updated",
                              faviconURL: nil,
                              isPrivate: false,
                              lastUsedTime: tab.lastUsedTime,
                              createdAtTime: tab.createdAtTime,
                              temporaryDocumentSession: [:],
                              moveGeneration: 2)
        let source = WindowData(id: UUID(), activeTabId: tab.id, tabData: [current])
        let paths = configureSavedWindow(source)
        mockFileManager.windowDataByPath?[paths.backup] = WindowData(id: source.id,
                                                                     activeTabId: tab.id,
                                                                     tabData: [tab.withMoveGeneration(2)])
        let subject = createSubject()

        let restored = await subject.fetchWindowData(uuid: source.id)

        XCTAssertEqual(restored?.tabData.first?.moveGeneration, 2)
        XCTAssertEqual(restored?.tabData.first?.siteUrl, current.siteUrl)
    }

    @MainActor
    func testClosingVersionedTab_removesStaleCopiesAndOwnBackupBeforeCanonicalRecord() async throws {
        let tab = createMockTabs()[0]
        let source = WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab])
        let paths = configureSavedWindow(source)
        let destinationID = UUID()
        let subject = createSubject()
        mockFileManager.failingWriteURLs = [paths.primary, paths.backup]
        _ = try await subject.moveTabs(withIDs: [tab.id],
                                       to: WindowData(id: destinationID, activeTabId: tab.id, tabData: []))
        mockFileManager.failingWriteURLs = []

        await subject.saveWindowData(window: WindowData(id: destinationID, activeTabId: tab.id, tabData: []), forced: true)
        try restartFileManager()
        let restarted = createSubject()

        for windowID in restarted.fetchWindowDataUUIDs() {
            let restored = await restarted.fetchWindowData(uuid: windowID)
            XCTAssertFalse(restored?.tabData.contains { $0.id == tab.id } == true)
        }
        XCTAssertTrue(mockFileManager.windowDataByPath?.values.allSatisfy { !$0.tabData.contains { $0.id == tab.id } } == true)
    }

    @MainActor
    func testClosingVersionedTab_whenStaleSourceCleanupFails_retainsLatestCanonicalContent() async throws {
        let tab = createMockTabs()[0]
        let source = WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab])
        let paths = configureSavedWindow(source)
        let destinationID = UUID()
        let subject = createSubject()
        mockFileManager.failingWriteURLs = [paths.primary, paths.backup]
        _ = try await subject.moveTabs(withIDs: [tab.id],
                                       to: WindowData(id: destinationID, activeTabId: tab.id, tabData: []))
        let latest = TabData(id: tab.id,
                             title: "Latest",
                             siteUrl: "https://example.com/latest",
                             faviconURL: nil,
                             isPrivate: false,
                             lastUsedTime: tab.lastUsedTime,
                             createdAtTime: tab.createdAtTime,
                             temporaryDocumentSession: [:])
        await subject.saveWindowData(window: WindowData(id: destinationID, activeTabId: tab.id, tabData: [latest]), forced: true)

        await subject.saveWindowData(window: WindowData(id: destinationID, activeTabId: tab.id, tabData: []), forced: true)
        try restartFileManager()
        let restarted = createSubject()
        let stale = await restarted.fetchWindowData(uuid: source.id)
        let current = await restarted.fetchWindowData(uuid: destinationID)

        XCTAssertTrue(stale?.tabData.isEmpty == true)
        XCTAssertEqual(current?.tabData.first?.siteUrl, latest.siteUrl)
    }

    @MainActor
    func testClosingVersionedTab_whenOwnBackupCannotBeCleaned_keepsCanonicalRecordAfterRestart() async throws {
        let tab = createMockTabs()[0]
        configureSavedWindow(WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab]))
        let destinationID = UUID()
        let subject = createSubject()
        _ = try await subject.moveTabs(withIDs: [tab.id],
                                       to: WindowData(id: destinationID, activeTabId: tab.id, tabData: []))
        let backupDirectory = try XCTUnwrap(mockFileManager.backupDirectoryURL)
        mockFileManager.failingWriteURLs = [backupDirectory.appendingPathComponent("window-\(destinationID.uuidString)")]

        await subject.saveWindowData(window: WindowData(id: destinationID, activeTabId: tab.id, tabData: []), forced: true)
        try restartFileManager()
        let restarted = createSubject()
        let restored = await restarted.fetchWindowData(uuid: destinationID)

        XCTAssertEqual(restored?.tabData.map(\.id), [tab.id])
        XCTAssertEqual(restored?.tabData.first?.moveGeneration, 1)
    }

    @MainActor
    func testWindowMerge_beforeDestinationCommit_keepsSourceDataAndDefersSourceFileRemoval() async throws {
        let tabs = Array(createMockTabs().prefix(2).reversed())
        let tab = tabs[0]
        let original = WindowData(id: UUID(), activeTabId: tab.id, tabData: tabs.map { $0.withMoveGeneration(1) })
        let paths = configureSavedWindow(original)
        let sourceWriter = createSubject()
        _ = await sourceWriter.fetchWindowData(uuid: original.id)
        let destinationID = UUID()
        let destinationWriter = createSubject()
        destinationWriter.prepareForWindowMerge(tabIDs: Set(tabs.map(\.id)), to: destinationID)

        await sourceWriter.saveWindowData(window: WindowData(id: original.id, activeTabId: tab.id, tabData: []), forced: true)
        await sourceWriter.removeWindowData(forUUIDs: [original.id])
        XCTAssertEqual(mockFileManager.windowDataByPath?[paths.primary]?.tabData.map(\.id), tabs.map(\.id))
        await destinationWriter.saveWindowData(window: WindowData(id: destinationID,
                                                                  activeTabId: tab.id,
                                                                  tabData: tabs), forced: true)

        XCTAssertNil(mockFileManager.windowDataByPath?[paths.primary])
        let destination = await destinationWriter.fetchWindowData(uuid: destinationID)
        XCTAssertEqual(destination?.tabData.first?.moveGeneration, 2)
    }

    @MainActor
    func testFetchWindowData_withAnUnrelatedUnreadableWindow_preservesTheReadableWindow() async throws {
        let window = createMockWindow(uuid: UUID())
        let paths = configureSavedWindow(window)
        let directory = try XCTUnwrap(mockFileManager.primaryDirectoryURL)
        let unreadableURL = directory.appendingPathComponent("window-\(UUID().uuidString)")
        mockFileManager.directoryContents?[directory, default: []].append(unreadableURL)
        let subject = createSubject()

        let restored = await subject.fetchWindowData(uuid: window.id)
        await subject.saveWindowData(window: window, forced: true)

        XCTAssertEqual(restored?.tabData.map(\.id), window.tabData.map(\.id))
        try assertSavedWindow(at: paths.primary, equals: window)
        do {
            _ = try await subject.fetchSavedTabIDs()
            XCTFail("Reconciliation must still reject an incomplete inventory")
        } catch {
            XCTAssertTrue(error is DefaultTabDataStore.TabDataError)
        }
    }

    @MainActor
    func testWindowMerge_oldDestinationSnapshotCannotDeleteThePendingSourceRecord() async throws {
        let tab = createMockTabs()[0]
        let source = WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab.withMoveGeneration(1)])
        let paths = configureSavedWindow(source)
        let subject = createSubject()
        _ = await subject.fetchWindowData(uuid: source.id)
        let destinationID = UUID()
        subject.prepareForWindowMerge(tabIDs: [tab.id], to: destinationID)

        await subject.saveWindowData(window: WindowData(id: destinationID, activeTabId: tab.id, tabData: []), forced: true)
        try assertSavedWindow(at: paths.primary, equals: source)
        let stillCanonical = await subject.fetchWindowData(uuid: source.id)
        XCTAssertEqual(stillCanonical?.tabData.first?.moveGeneration, 1)
        await subject.saveWindowData(window: WindowData(id: destinationID,
                                                        activeTabId: tab.id,
                                                        tabData: [tab]), forced: true)

        let committed = await subject.fetchWindowData(uuid: destinationID)
        XCTAssertEqual(committed?.tabData.map(\.id), [tab.id])
        XCTAssertEqual(committed?.tabData.first?.moveGeneration, 2)
    }

    @MainActor
    func testWindowMerge_firstTargetSnapshotCommitsBeforeTheThrottleCanCoalesceItsClose() async throws {
        let tab = createMockTabs()[0]
        let source = WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab.withMoveGeneration(1)])
        configureSavedWindow(source)
        let subject = createSubject(throttleTime: NSEC_PER_SEC)
        _ = await subject.fetchWindowData(uuid: source.id)
        let destinationID = UUID()
        subject.prepareForWindowMerge(tabIDs: [tab.id], to: destinationID)

        await subject.saveWindowData(window: WindowData(id: destinationID,
                                                        activeTabId: tab.id,
                                                        tabData: [tab]), forced: false)
        let firstCommit = await subject.fetchWindowData(uuid: destinationID)
        XCTAssertEqual(firstCommit?.tabData.first?.moveGeneration, 2)
        await subject.saveWindowData(window: WindowData(id: destinationID, activeTabId: tab.id, tabData: []), forced: true)

        XCTAssertTrue(mockFileManager.windowDataByPath?.values.allSatisfy { !$0.tabData.contains { $0.id == tab.id } } == true)
    }

    @MainActor
    func testRemoveTabs_whenStaleCleanupFails_preservesNewestCanonicalRecordRegardlessOfFileOrder() async throws {
        let tab = createMockTabs()[0]
        let source = WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab])
        let paths = configureSavedWindow(source)
        let latest = TabData(id: tab.id,
                             title: "Latest",
                             siteUrl: "https://example.com/latest",
                             faviconURL: nil,
                             isPrivate: false,
                             lastUsedTime: tab.lastUsedTime,
                             createdAtTime: tab.createdAtTime,
                             temporaryDocumentSession: [:],
                             moveGeneration: 1)
        let destination = WindowData(id: UUID(), activeTabId: tab.id, tabData: [latest])
        let primary = try XCTUnwrap(mockFileManager.primaryDirectoryURL)
        let backup = try XCTUnwrap(mockFileManager.backupDirectoryURL)
        let destinationPrimary = primary.appendingPathComponent("window-\(destination.id.uuidString)")
        let destinationBackup = backup.appendingPathComponent(destinationPrimary.lastPathComponent)
        mockFileManager.windowDataByPath?[destinationPrimary] = destination
        mockFileManager.windowDataByPath?[destinationBackup] = destination
        mockFileManager.directoryContents?[primary] = [destinationPrimary, paths.primary]
        mockFileManager.directoryContents?[backup] = [destinationBackup, paths.backup]
        mockFileManager.failingWriteURLs = [paths.primary]
        let subject = createSubject()

        do {
            try await subject.removeTabs(withIDs: [tab.id])
            XCTFail("The explicit deletion must report failed stale-copy cleanup")
        } catch {
            XCTAssertTrue(error is CocoaError)
        }
        try restartFileManager()
        let restarted = createSubject()
        let current = await restarted.fetchWindowData(uuid: destination.id)
        let stale = await restarted.fetchWindowData(uuid: source.id)

        XCTAssertEqual(current?.tabData.first?.siteUrl, latest.siteUrl)
        XCTAssertEqual(current?.tabData.first?.moveGeneration, 1)
        XCTAssertTrue(stale?.tabData.isEmpty == true)
    }

    @MainActor
    func testRemoveTabs_withCrossWindowStaleCopies_cleansBothBeforeRemovingEitherCanonicalRecord() async throws {
        let tabs = Array(createMockTabs().prefix(2))
        let first = WindowData(id: UUID(),
                               activeTabId: tabs[0].id,
                               tabData: [tabs[0].withMoveGeneration(2), tabs[1].withMoveGeneration(1)])
        let paths = configureSavedWindow(first)
        let second = WindowData(id: UUID(),
                                activeTabId: tabs[1].id,
                                tabData: [tabs[0].withMoveGeneration(1), tabs[1].withMoveGeneration(2)])
        let directory = try XCTUnwrap(mockFileManager.primaryDirectoryURL)
        let secondURL = directory.appendingPathComponent("window-\(second.id.uuidString)")
        mockFileManager.windowDataByPath?[secondURL] = second
        mockFileManager.directoryContents?[directory, default: []].append(secondURL)
        mockFileManager.failingWriteURLs = [secondURL]
        let subject = createSubject()

        do {
            try await subject.removeTabs(withIDs: Set(tabs.map(\.id)))
            XCTFail("Stale-copy cleanup must finish before either canonical record is removed")
        } catch {
            XCTAssertTrue(error is CocoaError)
        }

        XCTAssertEqual(mockFileManager.windowDataByPath?[paths.primary]?.tabData.map(\.id), [tabs[0].id])
        try restartFileManager()
        let restarted = createSubject()
        let currentFirst = await restarted.fetchWindowData(uuid: first.id)
        let currentSecond = await restarted.fetchWindowData(uuid: second.id)
        XCTAssertEqual(currentFirst?.tabData.first?.moveGeneration, 2)
        XCTAssertEqual(currentSecond?.tabData.first?.moveGeneration, 2)
    }

    @MainActor
    func testWindowMerge_beforeAnyOwnershipRead_protectsTheVersionedSourceUntilTargetCommit() async throws {
        let tab = createMockTabs()[0]
        let source = WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab.withMoveGeneration(1)])
        let paths = configureSavedWindow(source)
        let subject = createSubject()
        let destinationID = UUID()

        XCTAssertTrue(subject.prepareForWindowMerge(tabIDs: [tab.id], to: destinationID))
        await subject.removeWindowData(forUUIDs: [source.id])
        try assertSavedWindow(at: paths.primary, equals: source)
        await subject.saveWindowData(window: WindowData(id: destinationID,
                                                        activeTabId: tab.id,
                                                        tabData: [tab]), forced: false)

        XCTAssertNil(mockFileManager.windowDataByPath?[paths.primary])
        let committed = await subject.fetchWindowData(uuid: destinationID)
        XCTAssertEqual(committed?.tabData.map(\.id), [tab.id])
        XCTAssertEqual(committed?.tabData.first?.moveGeneration, 2)
    }

    @MainActor
    func testWindowMerge_withUnversionedRecords_doesNotRetainAnUnknownPendingTransfer() async throws {
        let tab = createMockTabs()[0]
        configureSavedWindow(WindowData(id: UUID(), activeTabId: tab.id, tabData: [tab]))
        let subject = createSubject()
        let destinationID = UUID()
        XCTAssertTrue(subject.prepareForWindowMerge(tabIDs: [tab.id], to: destinationID))

        await subject.saveWindowData(window: WindowData(id: destinationID,
                                                        activeTabId: tab.id,
                                                        tabData: [tab]), forced: false)

        XCTAssertFalse(subject.prepareForWindowMerge(tabIDs: [tab.id], to: UUID()))
        let saved = await subject.fetchWindowData(uuid: destinationID)
        XCTAssertNil(saved?.tabData.first?.moveGeneration)
    }

    @MainActor
    func testFailedRemovalCleanupPreservesOtherTabUpdatesAcrossRestartAndRetriesRemoval() async throws {
        let data = Array(createMockTabs().prefix(3))
        let window = WindowData(id: UUID(),
                                activeTabId: data[1].id,
                                tabData: [data[0].withMoveGeneration(1), data[1].withMoveGeneration(1)])
        let paths = configureSavedWindow(window)
        let primary = try XCTUnwrap(mockFileManager.primaryDirectoryURL)
        let staleWindow = WindowData(id: UUID(), activeTabId: data[0].id, tabData: [data[0]])
        let staleURL = primary.appendingPathComponent("window-\(staleWindow.id.uuidString)")
        mockFileManager.windowDataByPath?[staleURL] = staleWindow
        mockFileManager.directoryContents?[primary, default: []].append(staleURL)
        let unreadableID = UUID()
        let unreadableURL = primary.appendingPathComponent("window-\(unreadableID.uuidString)")
        mockFileManager.directoryContents?[primary, default: []].append(unreadableURL)
        let updated = TabData(id: data[1].id,
                              title: "Updated background tab",
                              siteUrl: "https://example.com/updated",
                              faviconURL: nil,
                              isPrivate: false,
                              lastUsedTime: data[1].lastUsedTime,
                              createdAtTime: data[1].createdAtTime,
                              temporaryDocumentSession: [:])
        let incoming = WindowData(id: window.id, activeTabId: updated.id, tabData: [updated, data[2]])
        let subject = createSubject()

        await subject.saveWindowData(window: incoming, forced: true)

        let saved = try XCTUnwrap(mockFileManager.windowDataByPath?[paths.primary])
        XCTAssertEqual(saved.tabData.map(\.id), [updated.id, data[2].id, data[0].id])
        XCTAssertEqual(saved.tabData.first?.siteUrl, updated.siteUrl)
        XCTAssertEqual(mockFileManager.windowDataByPath?[staleURL]?.tabData.map(\.id), [data[0].id])
        try restartFileManager()
        let restartedPrimary = try XCTUnwrap(mockFileManager.primaryDirectoryURL)
        let stillUnreadableURL = restartedPrimary.appendingPathComponent("window-\(unreadableID.uuidString)")
        mockFileManager.directoryContents?[restartedPrimary, default: []].append(stillUnreadableURL)
        let restarted = createSubject()
        let restored = await restarted.fetchWindowData(uuid: window.id)

        XCTAssertEqual(restored?.tabData.first?.siteUrl, updated.siteUrl)
        XCTAssertTrue(restored?.tabData.contains { $0.id == data[2].id } == true)
        XCTAssertTrue(restored?.tabData.contains { $0.id == data[0].id } == true)
        mockFileManager.removeFileAt(path: stillUnreadableURL)
        await restarted.saveWindowData(window: incoming, forced: true)
        let retried = await restarted.fetchWindowData(uuid: window.id)

        XCTAssertEqual(retried?.tabData.map(\.id), [updated.id, data[2].id])
        XCTAssertTrue(mockFileManager.windowDataByPath?.values.allSatisfy {
            !$0.tabData.contains { $0.id == data[0].id }
        } == true)
    }

    // MARK: - Helpers
    private enum TestError: Error {
        case failed
    }

    @discardableResult
    private func configureSavedWindow(_ window: WindowData) -> (primary: URL, backup: URL) {
        let profileDirectory = URL(fileURLWithPath: "/test-profile").appendingPathComponent(UUID().uuidString)
        let primaryDirectory = profileDirectory.appendingPathComponent("window-data")
        let backupDirectory = profileDirectory.appendingPathComponent("window-data-backup")
        let fileName = "window-\(window.id.uuidString)"
        let primary = primaryDirectory.appendingPathComponent(fileName)
        let backup = backupDirectory.appendingPathComponent(fileName)
        mockFileManager.primaryDirectoryURL = primaryDirectory
        mockFileManager.backupDirectoryURL = backupDirectory
        mockFileManager.directoryContents = [primaryDirectory: [primary], backupDirectory: [backup]]
        mockFileManager.windowDataByPath = [primary: window, backup: window]
        mockFileManager.fileExists = true
        return (primary, backup)
    }

    private func restartFileManager() throws {
        let original = try XCTUnwrap(mockFileManager)
        let restarted = MockTabFileManager()
        let root = URL(fileURLWithPath: "/test-restart").appendingPathComponent(UUID().uuidString)
        let primaryDirectory = root.appendingPathComponent("window-data")
        let backupDirectory = root.appendingPathComponent("window-data-backup")
        restarted.primaryDirectoryURL = primaryDirectory
        restarted.backupDirectoryURL = backupDirectory
        restarted.windowDataByPath = [:]
        restarted.directoryContents = [:]
        restarted.fileExists = true
        let primaryPath = original.primaryDirectoryURL?.standardizedFileURL.path
        for (url, window) in original.windowDataByPath ?? [:] {
            let directory = url.deletingLastPathComponent().standardizedFileURL.path == primaryPath
                ? primaryDirectory : backupDirectory
            let path = directory.appendingPathComponent(url.lastPathComponent)
            restarted.windowDataByPath?[path] = window
            restarted.directoryContents?[directory, default: []].append(path)
        }
        mockFileManager = restarted
    }

    private func assertSavedWindow(at url: URL,
                                   equals expected: WindowData,
                                   file: StaticString = #filePath,
                                   line: UInt = #line) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let actual = try XCTUnwrap(mockFileManager.windowDataByPath?[url], file: file, line: line)
        XCTAssertEqual(try encoder.encode(actual), try encoder.encode(expected), file: file, line: line)
    }

    @MainActor
    func createSubject(throttleTime: UInt64 = 100) -> TabDataStore {
        let subject = DefaultTabDataStore(fileManager: mockFileManager,
                                          throttleTime: throttleTime)
        trackForMemoryLeaks(subject)
        return subject
    }

    func createMockTabs() -> [TabData] {
        var tabs = [TabData]()
        for index in 0..<100 {
            tabs.append(TabData(id: UUID(),
                                title: "Test \(index)",
                                siteUrl: "https://test.com",
                                faviconURL: "https://test.com/favicon.ico",
                                isPrivate: false,
                                lastUsedTime: Date(),
                                createdAtTime: Date(),
                                temporaryDocumentSession: [:]))
        }
        return tabs
    }

    func createMockWindow(uuid: UUID) -> WindowData {
        let tabs = createMockTabs()
        return WindowData(id: uuid,
                          activeTabId: tabs[0].id,
                          tabData: tabs)
    }
}
