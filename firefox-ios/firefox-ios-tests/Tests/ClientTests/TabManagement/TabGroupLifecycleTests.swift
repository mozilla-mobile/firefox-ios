// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import XCTest
import Common
import TestKit
@testable import Client

final class TabGroupLifecycleTests: TabManagerTestsBase {
    // MARK: - Other windows

    @MainActor
    func testTabGroupsInOtherWindows_listsTheGroupsOtherWindowsHoldTabsIn() {
        let local = TabGroup(title: "Local")
        let held = TabGroup(title: "Held")
        let empty = TabGroup(title: "Empty")
        let subject = createSubject(groupManager: makeGroupManager(groups: [local]))
        subject.addTab(zombie: true, groupID: local.id)
        let other = openOtherWindow(groups: [held, empty], tabs: [makeTab(groupID: held.id)])

        XCTAssertEqual(subject.tabGroupsInOtherWindows(), [HostedTabGroup(group: held, windowUUID: other.windowUUID)])
    }

    @MainActor
    func testTabGroupsInOtherWindows_withFeatureDisabled_isEmpty() {
        let held = TabGroup(title: "Held")
        let subject = createSubject()
        let other = openOtherWindow(groups: [held], tabs: [makeTab(groupID: held.id)])

        XCTAssertTrue(subject.tabGroupsInOtherWindows().isEmpty)
        withExtendedLifetime(other) {}
    }

    // MARK: - Delete

    @MainActor
    func testDeleteTabGroup_closesMembersAndRemovesGroup() throws {
        let deleted = TabGroup(title: "Delete")
        let kept = TabGroup(title: "Keep")
        let groups = makeGroupManager(groups: [deleted, kept])
        let subject = createSubject(groupManager: groups)
        let ungrouped = subject.addTab(zombie: true)
        subject.addTab(zombie: true, groupID: deleted.id)
        let keptTab = subject.addTab(zombie: true, groupID: kept.id)

        try subject.deleteTabGroup(deleted.id)

        XCTAssertEqual(subject.tabs, [ungrouped, keptTab])
        XCTAssertNil(groups.group(withID: deleted.id))
        XCTAssertNotNil(groups.group(withID: kept.id))
    }

    @MainActor
    func testDeleteTabGroup_whenSelectedTabIsAMember_selectsMostRecentUngroupedTab() throws {
        let group = TabGroup(title: "Delete")
        let groups = makeGroupManager(groups: [group])
        let subject = createSubject(groupManager: groups)
        let ungrouped = subject.addTab(zombie: true)
        let member = subject.addTab(zombie: true, groupID: group.id)
        subject.selectTab(member)

        try subject.deleteTabGroup(group.id)

        XCTAssertEqual(subject.selectedTab, ungrouped)
        XCTAssertEqual(subject.tabs, [ungrouped])
    }

    @MainActor
    func testDeleteTabGroup_whenSelectedTabIsAMember_treatsTabsWithMissingGroupsAsUngrouped() throws {
        let group = TabGroup(title: "Delete")
        let groups = makeGroupManager(groups: [group])
        let subject = createSubject(groupManager: groups)
        let orphaned = subject.addTab(zombie: true, groupID: UUID())
        let member = subject.addTab(zombie: true, groupID: group.id)
        subject.selectTab(member)

        try subject.deleteTabGroup(group.id)

        XCTAssertEqual(subject.selectedTab, orphaned)
        XCTAssertEqual(subject.tabs, [orphaned])
    }

    @MainActor
    func testDeleteTabGroup_whenOnlyMembersRemain_opensANewUngroupedTab() throws {
        let group = TabGroup(title: "Delete")
        let groups = makeGroupManager(groups: [group])
        let subject = createSubject(groupManager: groups)
        let member = subject.addTab(zombie: true, groupID: group.id)
        subject.selectTab(member)

        try subject.deleteTabGroup(group.id)

        let selected = try XCTUnwrap(subject.selectedTab)
        XCTAssertNotEqual(selected, member)
        XCTAssertNil(selected.groupID)
        XCTAssertEqual(subject.tabs, [selected])
    }

    @MainActor
    func testDeleteTabGroup_withUnknownGroup_throwsWithoutClosingTabs() {
        let groups = makeGroupManager(groups: [])
        let subject = createSubject(groupManager: groups)
        let tab = subject.addTab(zombie: true, groupID: UUID())

        XCTAssertThrowsError(try subject.deleteTabGroup(UUID())) { error in
            XCTAssertEqual(error as? TabGroupManager.GroupError, .unknownGroup)
        }

        XCTAssertEqual(subject.tabs, [tab])
    }

    @MainActor
    func testDeleteTabGroup_withFeatureDisabled_throws() {
        let subject = createSubject()

        XCTAssertThrowsError(try subject.deleteTabGroup(UUID())) { error in
            XCTAssertEqual(error as? TabGroupManager.GroupError, .notLoaded)
        }
    }

    // MARK: - Ungroup

    @MainActor
    func testUngroupTabGroup_keepsTabsAndRemovesGroup() throws {
        let group = TabGroup(title: "Ungroup")
        let other = TabGroup(title: "Other")
        let groups = makeGroupManager(groups: [group, other])
        let subject = createSubject(groupManager: groups)
        let member = subject.addTab(zombie: true, groupID: group.id)
        let otherMember = subject.addTab(zombie: true, groupID: other.id)

        try subject.ungroupTabGroup(group.id)

        XCTAssertEqual(subject.tabs, [member, otherMember])
        XCTAssertNil(member.groupID)
        XCTAssertEqual(otherMember.groupID, other.id)
        XCTAssertNil(groups.group(withID: group.id))
    }

    @MainActor
    func testUngroupTabGroup_savesTheUngroupedTabsAndRemainingGroups() async throws {
        let group = TabGroup(title: "Ungroup")
        let other = TabGroup(title: "Other")
        let groups = makeGroupManager(groups: [group, other])
        let subject = createSubject(groupManager: groups)
        subject.tabRestoreHasFinished = true
        let member = subject.addTab(zombie: true, groupID: group.id)
        let saved = expectation(description: "Ungrouped window is saved")
        saved.assertForOverFulfill = false
        mockTabStore.onSave = { window in
            if window.tabGroupData.map(\.id) == [other.id] { saved.fulfill() }
        }

        try subject.ungroupTabGroup(group.id)
        await fulfillment(of: [saved], timeout: 5)

        let record = mockTabStore.saveWindowData?.tabData.first { $0.id.uuidString == member.tabUUID }
        XCTAssertNotNil(record)
        XCTAssertNil(record?.groupID)
        mockTabStore.onSave = nil
    }

    @MainActor
    func testUngroupTabGroup_withUnknownGroup_throwsWithoutChangingTabs() {
        let group = TabGroup(title: "Kept")
        let groups = makeGroupManager(groups: [group])
        let subject = createSubject(groupManager: groups)
        let member = subject.addTab(zombie: true, groupID: group.id)

        XCTAssertThrowsError(try subject.ungroupTabGroup(UUID()))

        XCTAssertEqual(member.groupID, group.id)
        XCTAssertEqual(groups.groups, [group])
    }

    // MARK: - Helpers

    @MainActor
    private func makeGroupManager(groups: [TabGroup],
                                  file: StaticString = #filePath,
                                  line: UInt = #line) -> TabGroupManager {
        let manager = TabGroupManager()
        manager.load(groups.map(\.data))
        trackForMemoryLeaks(manager, file: file, line: line)
        return manager
    }
}
