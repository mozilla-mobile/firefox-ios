// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import TestKit
import TabDataStore
@testable import Client

@MainActor
final class TabGroupManagerTests: XCTestCase {
    private var changeCount = 0

    private func createSubject(savedGroups: [TabGroup]? = [],
                               file: StaticString = #filePath,
                               line: UInt = #line) -> TabGroupManager {
        let subject = TabGroupManager()
        trackForMemoryLeaks(subject, file: file, line: line)
        if let savedGroups { subject.load(savedGroups.map(\.data)) }
        subject.onChange = { [weak self] in self?.changeCount += 1 }
        return subject
    }

    func testLoad_restoresSavedGroupsWithoutReportingAChange() {
        let stored = TabGroup(title: "Stored")

        let subject = createSubject(savedGroups: [stored])

        XCTAssertTrue(subject.isLoaded)
        XCTAssertEqual(subject.groups, [stored])
        XCTAssertEqual(changeCount, 0)
    }

    func testLoad_replacesTheCurrentGroups() {
        let subject = createSubject(savedGroups: [TabGroup(title: "Old")])
        let replacement = TabGroup(title: "New")

        subject.load([replacement.data])

        XCTAssertEqual(subject.groups, [replacement])
    }

    func testLoad_whenGroupIDIsDuplicated_keepsFirstGroup() {
        let first = TabGroup(title: "First")
        let duplicate = TabGroup(id: first.id, title: "Duplicate")
        let second = TabGroup(title: "Second")

        let subject = createSubject(savedGroups: [first, duplicate, second])

        XCTAssertEqual(subject.groups, [first, second])
    }

    func testMutations_requireLoad() {
        let subject = createSubject(savedGroups: nil)

        XCTAssertFalse(subject.isLoaded)
        XCTAssertThrowsError(try subject.createGroup(title: "Too early"))
        XCTAssertThrowsError(try subject.updateGroup(UUID(),
                                                     title: "Too early",
                                                     color: TabGroup.defaultColor,
                                                     icon: TabGroup.defaultIcon))
        XCTAssertThrowsError(try subject.deleteGroup(UUID()))
        XCTAssertTrue(subject.groups.isEmpty)
        XCTAssertEqual(changeCount, 0)
    }

    func testCreateGroup_appendsGroupAndReportsChange() throws {
        let subject = createSubject()
        let color = CodableColor(red: 0.6, green: 0.2, blue: 0.8)

        let first = try subject.createGroup(title: "First")
        let second = try subject.createGroup(title: "Second", color: color)

        XCTAssertEqual(subject.groups.map(\.id), [first, second])
        XCTAssertEqual(subject.group(withID: second)?.color, color)
        XCTAssertEqual(subject.group(withID: first)?.icon, TabGroup.defaultIcon)
        XCTAssertTrue(subject.containsGroup(first))
        XCTAssertEqual(changeCount, 2)
    }

    func testUpdateGroup_changesTitleColorAndIconAndKeepsIdentity() throws {
        let subject = createSubject()
        let groupID = try subject.createGroup(title: "Before")
        let color = CodableColor(red: 0.1, green: 0.8, blue: 0.3)

        try subject.updateGroup(groupID, title: "After", color: color, icon: .sfSymbol("bag.fill"))

        let group = try XCTUnwrap(subject.group(withID: groupID))
        XCTAssertEqual(group.title, "After")
        XCTAssertEqual(group.color, color)
        XCTAssertEqual(group.icon, .sfSymbol("bag.fill"))
        XCTAssertEqual(subject.groups, [group])
        XCTAssertEqual(changeCount, 2)
    }

    func testChanges_postDidChangeForThisManager() throws {
        let subject = createSubject(savedGroups: nil)
        let other = createSubject()
        let changed = expectation(forNotification: TabGroupManager.didChange, object: subject)
        changed.expectedFulfillmentCount = 4
        let otherChanged = expectation(forNotification: TabGroupManager.didChange, object: other)
        otherChanged.isInverted = true

        subject.load([])
        let groupID = try subject.createGroup(title: "Work", color: TabGroup.defaultColor, icon: .sfSymbol("bag.fill"))
        try subject.updateGroup(groupID, title: "Home", color: TabGroup.defaultColor, icon: TabGroup.defaultIcon)
        try subject.deleteGroup(groupID)

        wait(for: [changed, otherChanged], timeout: 0.5)
    }

    func testDeleteGroup_removesOnlyThatGroup() throws {
        let subject = createSubject()
        let deleted = try subject.createGroup(title: "Delete")
        let kept = try subject.createGroup(title: "Keep")

        try subject.deleteGroup(deleted)

        XCTAssertNil(subject.group(withID: deleted))
        XCTAssertFalse(subject.containsGroup(deleted))
        XCTAssertEqual(subject.groups.map(\.id), [kept])
        XCTAssertEqual(changeCount, 3)
    }

    func testUnknownGroup_isRejectedWithoutReportingAChange() {
        let subject = createSubject()

        XCTAssertThrowsError(try subject.updateGroup(UUID(),
                                                     title: "Missing",
                                                     color: TabGroup.defaultColor,
                                                     icon: TabGroup.defaultIcon))
        XCTAssertThrowsError(try subject.deleteGroup(UUID()))

        XCTAssertEqual(changeCount, 0)
    }

    func testGroups_roundTripThroughSavedData() throws {
        let subject = createSubject()
        try subject.createGroup(title: "Work", color: CodableColor(red: 0.3, green: 0.5, blue: 0.7))
        let restored = createSubject(savedGroups: nil)

        restored.load(subject.groups.map(\.data))

        XCTAssertEqual(restored.groups, subject.groups)
    }
}
