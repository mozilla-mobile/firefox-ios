// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import XCTest
import TabDataStore
import Common
import Shared
import TestKit
@testable import Client

final class TabManagerGroupMembershipTests: TabManagerTestsBase {
    private let restorePaths = [false, true]

    // MARK: - Restore

    @MainActor
    func testRestore_loadsWindowGroupsAndMembershipFromWindowData() async throws {
        for usesTabRestorer in restorePaths {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let group = TabGroup(title: "Work")
            let groups = TabGroupManager()
            let records = [makeTabData(groupID: group.id), makeTabData()]

            let subject = try await restoreSubject(records: records, groups: [group], groupManager: groups)

            XCTAssertTrue(groups.isLoaded, "usesTabRestorer: \(usesTabRestorer)")
            XCTAssertEqual(groups.groups, [group], "usesTabRestorer: \(usesTabRestorer)")
            XCTAssertEqual(subject.tabs.map(\.tabUUID), records.map(\.id.uuidString), "usesTabRestorer: \(usesTabRestorer)")
            XCTAssertEqual(subject.tabs.map(\.groupID), [group.id, nil], "usesTabRestorer: \(usesTabRestorer)")
        }
    }

    @MainActor
    func testRestore_withMissingGroup_movesTabToAllTabsAndSavesIt() async throws {
        for usesTabRestorer in restorePaths {
            setIsDeeplinkOptimizationRefactorEnabled(usesTabRestorer)
            let group = TabGroup(title: "Kept")
            let kept = makeTabData(groupID: group.id)
            let orphaned = makeTabData(groupID: UUID())
            let saved = expectation(description: "Fallback is saved")
            saved.assertForOverFulfill = false
            mockTabStore.onSave = { window in
                let record = window.tabData.first { $0.id == orphaned.id }
                if let record, record.groupID == nil { saved.fulfill() }
            }

            let subject = try await restoreSubject(records: [kept, orphaned],
                                                   groups: [group],
                                                   groupManager: TabGroupManager())
            await fulfillment(of: [saved], timeout: 5)

            XCTAssertEqual(subject.tabs.map(\.groupID), [group.id, nil], "usesTabRestorer: \(usesTabRestorer)")
            XCTAssertEqual(mockTabStore.saveWindowData?.tabData.map(\.groupID),
                           [group.id, nil],
                           "usesTabRestorer: \(usesTabRestorer)")
            XCTAssertEqual(mockTabStore.saveWindowData?.tabGroupData, [group.data], "usesTabRestorer: \(usesTabRestorer)")
            mockTabStore.onSave = nil
        }
    }

    @MainActor
    func testRestore_withPrivateRecordCarryingGroupID_restoresItUngrouped() async throws {
        mockProfile.prefs.setBool(false, forKey: PrefsKeys.Settings.closePrivateTabs)
        let group = TabGroup(title: "Work")
        let record = makeTabData(isPrivate: true, groupID: group.id)

        let subject = try await restoreSubject(records: [makeTabData(), record],
                                               groups: [group],
                                               groupManager: TabGroupManager())

        let privateTab = try XCTUnwrap(subject.tabs.first { $0.tabUUID == record.id.uuidString })
        XCTAssertTrue(privateTab.isPrivate)
        XCTAssertNil(privateTab.groupID)
    }

    @MainActor
    func testRestoreTabs_whenSkipped_startsWithNoGroups() async throws {
        let groups = TabGroupManager()
        let subject = createSubject(shouldSkipSessionRestore: true, groupManager: groups)

        subject.restoreTabs()

        XCTAssertTrue(groups.isLoaded)
        XCTAssertTrue(groups.groups.isEmpty)
    }

    // MARK: - Save

    @MainActor
    func testSavedTabData_includesGroupIDForNormalTabsOnly() async throws {
        mockProfile.prefs.setBool(false, forKey: PrefsKeys.Settings.closePrivateTabs)
        let groupID = UUID()
        let grouped = Tab(profile: mockProfile, groupID: groupID, windowUUID: tabWindowUUID)
        let ungrouped = Tab(profile: mockProfile, windowUUID: tabWindowUUID)
        let privateTab = Tab(profile: mockProfile, isPrivate: true, windowUUID: tabWindowUUID)
        privateTab.groupID = groupID
        let subject = createSubject(tabs: [grouped, ungrouped, privateTab])

        let saved = subject.tabDataForWindowMerge()

        XCTAssertEqual(saved.map(\.id.uuidString), [grouped, ungrouped, privateTab].map(\.tabUUID))
        XCTAssertEqual(saved.map(\.groupID), [groupID, nil, nil])
    }

    @MainActor
    func testGroupChange_savesGroupsWithTheWindowsTabs() async throws {
        let groups = TabGroupManager()
        let subject = try await restoreSubject(records: [makeTabData()], groupManager: groups)
        let saved = expectation(description: "Groups are saved with the window")
        saved.assertForOverFulfill = false
        mockTabStore.onSave = { window in
            if window.tabGroupData.map(\.title) == ["Work"] { saved.fulfill() }
        }

        let groupID = try groups.createGroup(title: "Work")
        await fulfillment(of: [saved], timeout: 5)

        XCTAssertEqual(mockTabStore.saveWindowData?.id, subject.windowUUID)
        XCTAssertEqual(mockTabStore.saveWindowData?.tabGroupData.map(\.id), [groupID])
        mockTabStore.onSave = nil
    }

    @MainActor
    func testEachWindow_ownsItsGroups() throws {
        let first = TabManagerImplementation(profile: mockProfile,
                                             imageStore: mockDiskImageStore,
                                             uuid: ReservedWindowUUID(uuid: UUID(), isNew: false),
                                             tabDataStore: mockTabStore,
                                             isTabGroupsEnabled: true,
                                             tabSessionStore: mockSessionStore,
                                             themeManager: mockThemeManager)
        let second = TabManagerImplementation(profile: mockProfile,
                                              imageStore: mockDiskImageStore,
                                              uuid: ReservedWindowUUID(uuid: UUID(), isNew: false),
                                              tabDataStore: mockTabStore,
                                              isTabGroupsEnabled: true,
                                              tabSessionStore: mockSessionStore,
                                              themeManager: mockThemeManager)
        trackForMemoryLeaks(first)
        trackForMemoryLeaks(second)

        let firstGroups = try XCTUnwrap(first.tabGroupManager)
        let secondGroups = try XCTUnwrap(second.tabGroupManager)
        XCTAssertFalse(firstGroups === secondGroups)
    }

    // MARK: - Window merge

    @MainActor
    func testWindowMerge_movesGroupsWithTheirTabs() {
        let existing = TabGroup(title: "Existing")
        let moved = TabGroup(title: "Moved")
        let groups = TabGroupManager()
        groups.load([existing.data])
        let subject = createSubject(groupManager: groups)
        let records = [makeTabData(groupID: moved.id), makeTabData()]

        subject.addTabGroups(fromWindowMergeData: [moved.data, existing.data])
        subject.addTabs(fromWindowMergeData: records)

        XCTAssertEqual(groups.groups, [existing, moved])
        XCTAssertEqual(subject.tabs.map(\.tabUUID), records.map(\.id.uuidString))
        XCTAssertEqual(subject.tabs.map(\.groupID), [moved.id, nil])
        XCTAssertEqual(subject.tabGroupDataForWindowMerge(), [existing.data, moved.data])
    }

    // MARK: - Feature flag

    @MainActor
    func testFeatureDisabled_keepsSavedGroupsAndMembership() async throws {
        let group = TabGroup(title: "Work")
        let record = makeTabData(groupID: group.id)

        let subject = try await restoreSubject(records: [record], groups: [group], groupManager: nil)

        XCTAssertNil(subject.tabGroupManager)
        XCTAssertEqual(subject.tabs.first?.groupID, record.groupID)
        XCTAssertEqual(subject.tabDataForWindowMerge().first?.groupID, record.groupID)
        XCTAssertEqual(subject.tabGroupDataForWindowMerge(), [group.data])
    }

    @MainActor
    func testFeatureDisabled_ignoresProvidedManager() {
        let subject = TabManagerImplementation(profile: mockProfile,
                                               imageStore: mockDiskImageStore,
                                               uuid: ReservedWindowUUID(uuid: UUID(), isNew: false),
                                               tabDataStore: mockTabStore,
                                               tabGroupManager: TabGroupManager(),
                                               isTabGroupsEnabled: false,
                                               tabSessionStore: mockSessionStore,
                                               themeManager: mockThemeManager)
        trackForMemoryLeaks(subject)

        XCTAssertNil(subject.tabGroupManager)
    }

    // MARK: - Helpers

    @MainActor
    private func restoreSubject(records: [TabData],
                                groups: [TabGroup] = [],
                                groupManager: (any TabGroupManaging)?,
                                file: StaticString = #filePath,
                                line: UInt = #line) async throws -> TabManagerImplementation {
        let windowUUID = UUID()
        mockTabStore.fetchTabWindowData = WindowData(id: windowUUID,
                                                     activeTabId: records[0].id,
                                                     tabData: records,
                                                     tabGroupData: groups.map(\.data))
        let subject = createSubject(windowUUID: windowUUID, groupManager: groupManager, file: file, line: line)
        let restored = expectation(description: "Tabs restored")
        subject.restoreTabs()
        AppEventQueue.wait(for: .tabRestoration(windowUUID)) {
            restored.fulfill()
        }
        await fulfillment(of: [restored], timeout: 5)
        return subject
    }

    private func makeTabData(isPrivate: Bool = false, groupID: UUID? = nil) -> TabData {
        TabData(id: UUID(),
                title: "Firefox",
                siteUrl: "https://example.com/\(UUID().uuidString)",
                faviconURL: "",
                isPrivate: isPrivate,
                lastUsedTime: Date(),
                createdAtTime: Date(),
                temporaryDocumentSession: [:],
                groupID: groupID)
    }
}
