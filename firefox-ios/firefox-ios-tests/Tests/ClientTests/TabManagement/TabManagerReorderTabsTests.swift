// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import XCTest
import Shared
@testable import Client

final class TabManagerReorderTabsTests: TabManagerTestsBase {
    // MARK: - reorderTabs

    @MainActor
    func testReorderGroupTabs_preservesOtherGroupsPrivateInactiveAndSelectedTabs() async throws {
        mockProfile.prefs.setBool(false, forKey: PrefsKeys.Settings.closePrivateTabs)
        let normal = generateTabs(count: 7)
        let privateTabs = generateTabs(ofType: .privateAny, count: 2)
        let tabs = [normal[0], privateTabs[0], normal[1], normal[2], normal[3],
                    normal[4], privateTabs[1], normal[5], normal[6]]
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let subject = createSubject(tabs: tabs, groupManager: groups)
        let work = try groups.createGroup(title: "Work")
        let other = try groups.createGroup(title: "Other")
        try groups.moveTabs([normal[0], normal[3], normal[4], normal[6]], to: work)
        try groups.moveTabs([normal[1], normal[5]], to: other)
        normal[3].lastExecutedTime = testDate.toTimestamp()
        subject.selectTab(normal[0])
        let lastUsed = normal[0].lastExecutedTime

        subject.reorderTabs([normal[6].tabUUID, normal[0].tabUUID, normal[4].tabUUID])

        XCTAssertEqual(subject.tabs, [normal[6], privateTabs[0], normal[1], normal[2], normal[3],
                                      normal[0], privateTabs[1], normal[5], normal[4]])
        XCTAssertTrue(subject.selectedTab === normal[0])
        XCTAssertEqual(normal[0].lastExecutedTime, lastUsed)
        XCTAssertEqual(groups.tabIDs(in: work), [normal[6], normal[3], normal[0], normal[4]].map(\.tabUUID))
        XCTAssertEqual(groups.tabIDs(in: other), [normal[1], normal[5]].map(\.tabUUID))
        XCTAssertEqual(normal[3].lastExecutedTime, testDate.toTimestamp())
        try await groups.savePendingChanges()
    }

    @MainActor
    func testReorderUngroupedTabs_preservesGroupedSlotsAndMembership() async throws {
        let tabs = generateTabs(count: 4)
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let subject = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTabs([tabs[1], tabs[3]], to: groupID)

        subject.reorderTabs([tabs[2].tabUUID, tabs[0].tabUUID])

        XCTAssertEqual(subject.tabs, [tabs[2], tabs[1], tabs[0], tabs[3]])
        XCTAssertEqual(groups.tabIDs(in: groupID), [tabs[1].tabUUID, tabs[3].tabUUID])
        XCTAssertNil(tabs[0].groupID)
        XCTAssertNil(tabs[2].groupID)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testReorderGroupTabs_rejectsDuplicatesMissingTabsMixedMembershipAndPrivateTabs() async throws {
        let normal = generateTabs(count: 4)
        let privateTab = try XCTUnwrap(generateTabs(ofType: .privateAny, count: 1).first)
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let subject = createSubject(tabs: normal + [privateTab], groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTabs([normal[0], normal[2]], to: groupID)
        let invalidOrders = [[], [normal[0].tabUUID, normal[0].tabUUID], [normal[0].tabUUID, UUID().uuidString],
                             [normal[0].tabUUID, normal[1].tabUUID], [normal[0].tabUUID, privateTab.tabUUID]]

        for order in invalidOrders {
            subject.reorderTabs(order)
            XCTAssertEqual(subject.tabs, normal + [privateTab])
            XCTAssertEqual(groups.tabIDs(in: groupID), [normal[0].tabUUID, normal[2].tabUUID])
        }
        subject.isRestoringTabs = true
        subject.reorderTabs([normal[2].tabUUID, normal[0].tabUUID])
        XCTAssertEqual(subject.tabs, normal + [privateTab])
        try await groups.savePendingChanges()
    }

    @MainActor
    func testReorderGroupTabs_whenHostedInAnotherWindow_preservesOrderAndMembership() async throws {
        let tabs = generateTabs(count: 2)
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let subject = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTabs(tabs, to: groupID)
        let otherWindow = UUID()
        groups.moveGroupsForWindowMerge(Set(tabs.map(\.tabUUID)), to: otherWindow)

        subject.reorderTabs(tabs.reversed().map(\.tabUUID))

        XCTAssertEqual(subject.tabs, tabs)
        XCTAssertEqual(groups.tabIDs(in: groupID), tabs.map(\.tabUUID))
        XCTAssertEqual(groups.activeWindow(for: groupID), otherWindow)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testReorderTabs_whenWindowIsClosed_preservesOrderAndMembership() async throws {
        let tabs = generateTabs(count: 3)
        let groups = TabGroupManager(storage: mockGroupStorage)
        try await groups.restore()
        let subject = createSubject(tabs: tabs, groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        try groups.moveTabs([tabs[1]], to: groupID)
        subject.prepareForWindowClose()

        subject.reorderTabs([tabs[2].tabUUID, tabs[0].tabUUID])

        XCTAssertEqual(subject.tabs, tabs)
        XCTAssertEqual(groups.tabIDs(in: groupID), [tabs[1].tabUUID])
        XCTAssertNil(groups.activeWindow(for: groupID))
        try await groups.savePendingChanges()
    }

    @MainActor
    func testReorderTabs_movesTabForward_withinNormalTabs() {
        let normalTabs = generateTabs(ofType: .normal, count: 3)
        let subject = createSubject(tabs: normalTabs)
        let firstTab = subject.normalTabs[0]

        subject.reorderTabs(isPrivate: false, fromIndex: 0, toIndex: 2)

        XCTAssertEqual(subject.normalTabs[2], firstTab, "Tab should have moved to index 2")
    }

    @MainActor
    func testReorderTabs_movesTabBackward_withinNormalTabs() {
        let normalTabs = generateTabs(ofType: .normal, count: 3)
        let subject = createSubject(tabs: normalTabs)
        let lastTab = subject.normalTabs[2]

        subject.reorderTabs(isPrivate: false, fromIndex: 2, toIndex: 0)

        XCTAssertEqual(subject.normalTabs[0], lastTab, "Tab should have moved to index 0")
    }

    @MainActor
    func testReorderTabs_doesNotAffectPrivateTabs_whenReorderingNormalTabs() {
        let normalTabs = generateTabs(ofType: .normal, count: 3)
        let privateTabs = generateTabs(ofType: .privateAny, count: 2)
        let subject = createSubject(tabs: normalTabs + privateTabs)
        let privateTabsBeforeReorder = subject.privateTabs

        subject.reorderTabs(isPrivate: false, fromIndex: 0, toIndex: 2)

        XCTAssertEqual(subject.privateTabs, privateTabsBeforeReorder, "Private tabs should be unaffected")
    }

    @MainActor
    func testReorderTabs_reordersPrivateTabs_independently() {
        let normalTabs = generateTabs(ofType: .normal, count: 2)
        let privateTabs = generateTabs(ofType: .privateAny, count: 3)
        let subject = createSubject(tabs: normalTabs + privateTabs)
        let firstPrivateTab = subject.privateTabs[0]
        let normalTabsBeforeReorder = subject.normalTabs

        subject.reorderTabs(isPrivate: true, fromIndex: 0, toIndex: 2)

        XCTAssertEqual(subject.privateTabs[2], firstPrivateTab, "First private tab should have moved to index 2")
        XCTAssertEqual(subject.normalTabs, normalTabsBeforeReorder, "Normal tabs should be unaffected")
    }

    @MainActor
    func testReorderTabs_updatesSelectedIndex_afterReorder() {
        let normalTabs = generateTabs(ofType: .normal, count: 3)
        let subject = createSubject(tabs: normalTabs)
        guard let firstTab = subject.normalTabs.first else {
            XCTFail("Test did not meet preconditions")
            return
        }

        subject.selectTab(firstTab)
        XCTAssertEqual(subject.selectedIndex, 0)

        subject.reorderTabs(isPrivate: false, fromIndex: 0, toIndex: 2)

        XCTAssertEqual(subject.selectedTab, firstTab, "Selected tab should remain the same")
        XCTAssertEqual(subject.selectedIndex, 2, "Selected index should reflect the tab's new position")
    }

    @MainActor
    func testReorderTabs_doesNothing_whenIndexOutOfBounds() {
        let normalTabs = generateTabs(ofType: .normal, count: 3)
        let subject = createSubject(tabs: normalTabs)
        let tabsBeforeReorder = subject.normalTabs

        subject.reorderTabs(isPrivate: false, fromIndex: 10, toIndex: 0)
        XCTAssertEqual(subject.normalTabs, tabsBeforeReorder, "Order should not change when fromIndex is out of bounds")

        subject.reorderTabs(isPrivate: false, fromIndex: 0, toIndex: 10)
        XCTAssertEqual(subject.normalTabs, tabsBeforeReorder, "Order should not change when toIndex is out of bounds")
    }
}
