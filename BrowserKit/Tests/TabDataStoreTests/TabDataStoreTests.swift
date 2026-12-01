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

        XCTAssertEqual(mockFileManager.windowDataDirectoryCalledCount, 2)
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

        XCTAssertEqual(mockFileManager.windowDataDirectoryCalledCount, 4)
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

        XCTAssertEqual(mockFileManager.windowDataDirectoryCalledCount, 8)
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

        XCTAssertEqual(mockFileManager.windowDataDirectoryCalledCount, 1)
        XCTAssertEqual(mockFileManager.contentsOfDirectoryCalledCount, 0)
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
