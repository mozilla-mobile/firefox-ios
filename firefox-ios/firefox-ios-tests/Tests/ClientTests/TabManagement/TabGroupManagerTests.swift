// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import TestKit
import Common
@testable import Client

@MainActor
final class TabGroupManagerTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies(injectedProfile: MockProfile.unmanaged())
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    private func createSubject(storage: MockTabGroupStorage = MockTabGroupStorage(),
                               logger: Logger = MockLogger(),
                               shouldRestore: Bool = true,
                               file: StaticString = #filePath,
                               line: UInt = #line) async throws -> TabGroupManager {
        let subject = TabGroupManager(storage: storage, logger: logger)
        trackForMemoryLeaks(subject, file: file, line: line)
        addTeardownBlock { @MainActor [weak subject] in
            try? await subject?.savePendingChanges()
        }
        if shouldRestore { try await subject.restore() }
        return subject
    }

    private func makeTab(window: UUID = UUID()) -> Tab {
        let tab = Tab(profile: MockProfile.unmanaged(), windowUUID: window)
        tab.url = URL(string: "https://example.com")
        return tab
    }

    func testDeleteGroup_whileRemovingSavedTabs_rejectsMembershipMovesAndConcurrentDeletion() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Delete")
        let otherGroup = try manager.createGroup(title: "Other")
        let member = makeTab()
        let otherTab = makeTab(window: member.windowUUID)
        manager.registerTab(member)
        manager.registerTab(otherTab)
        try manager.moveTab(member, to: group)
        try manager.moveTab(otherTab, to: otherGroup)
        let removal = SuspendedTabRemoval()
        let deletion = Task { try await manager.deleteGroup(group, removingTabs: removal.remove) }
        await fulfillment(of: [removal.started], timeout: 5)
        defer { removal.resume() }

        XCTAssertThrowsError(try manager.moveTab(member, to: otherGroup))
        XCTAssertThrowsError(try manager.moveTab(member, to: nil))
        XCTAssertThrowsError(try manager.moveTab(otherTab, to: group))
        XCTAssertThrowsError(try manager.deleteGroup(group))
        var concurrentRemovalCalled = false
        do {
            try await manager.deleteGroup(group) { _ in concurrentRemovalCalled = true }
            XCTFail("Expected concurrent deletion to be rejected")
        } catch {
            guard case TabGroupManager.GroupError.groupDeletionInProgress = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
        XCTAssertFalse(concurrentRemovalCalled)
        XCTAssertEqual(manager.tabIDs(in: group), [member.tabUUID])
        XCTAssertEqual(manager.groupID(for: otherTab.tabUUID), otherGroup)
        XCTAssertEqual(removal.removedTabIDs, [member.tabUUID])

        removal.resume()
        try await deletion.value

        XCTAssertEqual(manager.groups.map(\.id), [otherGroup])
        XCTAssertNil(member.groupID)
        XCTAssertEqual(otherTab.groupID, otherGroup)
    }

    func testDeleteGroup_whenSavedTabRemovalFails_preservesMetadataAndAllowsRetry() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Retry")
        let member = makeTab()
        manager.registerTab(member)
        try manager.moveTab(member, to: group)
        try await manager.savePendingChanges()
        let expected = manager.groups
        let removal = SuspendedTabRemoval()
        removal.shouldFail = true
        let deletion = Task { try await manager.deleteGroup(group, removingTabs: removal.remove) }
        await fulfillment(of: [removal.started], timeout: 5)
        defer { removal.resume() }

        removal.resume()
        do {
            try await deletion.value
            XCTFail("Expected saved tab removal to fail")
        } catch {
            guard case SuspendedTabRemoval.Failure.save = error else { return XCTFail("Unexpected error: \(error)") }
        }

        XCTAssertEqual(manager.groups, expected)
        XCTAssertEqual(member.groupID, group)
        XCTAssertEqual(manager.activeWindow(for: group), member.windowUUID)
        try await manager.deleteGroup(group) { tabIDs in
            XCTAssertEqual(tabIDs, [member.tabUUID])
        }
        XCTAssertTrue(manager.groups.isEmpty)
    }

    func testReconcileMembership_whileDeletingGroup_preservesPendingMembersAndAllowsRestoration() async throws {
        let member = makeTab()
        let missingID = UUID().uuidString
        let group = TabGroup(title: "Delete", tabIDs: [member.tabUUID, missingID])
        let other = TabGroup(title: "Other", tabIDs: [UUID().uuidString])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [group, other]))
        let manager = try await createSubject(storage: storage)
        manager.registerTab(member)
        let removal = SuspendedTabRemoval()
        let deletion = Task { try await manager.deleteGroup(group.id, removingTabs: removal.remove) }
        await fulfillment(of: [removal.started], timeout: 5)
        defer { removal.resume() }

        manager.reconcileMembership(with: [])

        XCTAssertEqual(manager.tabIDs(in: group.id), group.tabIDs)
        XCTAssertTrue(manager.tabIDs(in: other.id).isEmpty)
        XCTAssertTrue(manager.canRestoreTab(member.tabUUID, in: member.windowUUID))
        manager.removeTab(member.tabUUID)
        XCTAssertEqual(manager.tabIDs(in: group.id), [missingID])

        removal.resume()
        try await deletion.value

        XCTAssertEqual(manager.groups.map(\.id), [other.id])
    }

    func testLoadOnceAndNoWritesForReading() async throws {
        let storage = MockTabGroupStorage()
        let manager = try await createSubject(storage: storage)
        try await manager.restore()
        let count = await storage.loadCount
        let writes = await storage.savedSnapshots
        XCTAssertEqual(count, 1)
        XCTAssertTrue(writes.isEmpty)
        XCTAssertTrue(manager.groups.isEmpty)
    }

    func testRestore_whenTabAppearsInMultipleGroups_keepsFirstMembership() async throws {
        let firstID = UUID().uuidString
        let secondID = UUID().uuidString
        let firstGroup = TabGroup(title: "First", tabIDs: [firstID, firstID])
        let secondGroup = TabGroup(title: "Second", tabIDs: [firstID, secondID])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [firstGroup, secondGroup]))

        let manager = try await createSubject(storage: storage)

        XCTAssertEqual(manager.tabIDs(in: firstGroup.id), [firstID])
        XCTAssertEqual(manager.tabIDs(in: secondGroup.id), [secondID])
        XCTAssertEqual(manager.groupID(for: firstID), firstGroup.id)
        XCTAssertEqual(manager.groupID(for: secondID), secondGroup.id)
    }

    func testRestore_whenGroupIDIsDuplicated_keepsFirstGroupAndIgnoresDuplicateMembership() async throws {
        let firstTabID = UUID().uuidString
        let secondTabID = UUID().uuidString
        let ignoredTabID = UUID().uuidString
        let firstGroup = TabGroup(title: "First", tabIDs: [firstTabID])
        let duplicateGroup = TabGroup(id: firstGroup.id, title: "Duplicate", tabIDs: [secondTabID, ignoredTabID])
        let secondGroup = TabGroup(title: "Second", tabIDs: [secondTabID])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [firstGroup, duplicateGroup, secondGroup]))

        let manager = try await createSubject(storage: storage)

        XCTAssertEqual(manager.groups, [firstGroup, secondGroup])
        XCTAssertEqual(manager.groupID(for: firstTabID), firstGroup.id)
        XCTAssertEqual(manager.groupID(for: secondTabID), secondGroup.id)
        XCTAssertNil(manager.groupID(for: ignoredTabID))
        let writes = await storage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
    }

    func testRestore_whenStorageFails_logsAtFatalLevelAndRethrows() async throws {
        let storage = MockTabGroupStorage()
        await storage.setFailure(load: true)
        let logger = MockLogger()
        let subject = try await createSubject(storage: storage, logger: logger, shouldRestore: false)

        do {
            try await subject.restore()
            XCTFail("Expected load failure")
        } catch MockTabGroupStorage.Failure.load {}

        XCTAssertEqual(logger.savedMessage, "Could not restore tab groups")
        XCTAssertEqual(logger.savedLevel, .fatal)
        XCTAssertEqual(logger.savedCategory, .tabs)
        XCTAssertEqual(logger.savedExtra?["error"], MockTabGroupStorage.Failure.load.telemetryDescription)
    }

    func testMutationsRequireSuccessfulLoad() async throws {
        let storage = MockTabGroupStorage()
        await storage.setFailure(load: true)
        let manager = try await createSubject(storage: storage, shouldRestore: false)
        do {
            try await manager.restore()
            XCTFail("Expected load failure")
        } catch {}
        XCTAssertThrowsError(try manager.createGroup(title: "Unsafe overwrite"))
        let writes = await storage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
        await storage.setFailure()
        try await manager.restore()
        XCTAssertTrue(manager.isLoaded)
    }

    func testTabRemovalWhileLoadFailsIsAppliedAfterSuccessfulRetry() async throws {
        let removedID = UUID().uuidString
        let retainedID = UUID().uuidString
        let group = TabGroup(title: "Group", tabIDs: [removedID, retainedID])
        let unrelated = TabGroup(title: "Unrelated", tabIDs: [UUID().uuidString])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [group, unrelated]))
        await storage.setFailure(load: true)
        let manager = try await createSubject(storage: storage, shouldRestore: false)
        do {
            try await manager.restore()
            XCTFail("Expected load failure")
        } catch {}

        manager.removeTab(removedID)
        do {
            try await manager.restore()
            XCTFail("Expected retry to fail while storage is unavailable")
        } catch {}
        let writesBeforeRecovery = await storage.savedSnapshots
        XCTAssertTrue(writesBeforeRecovery.isEmpty)

        await storage.setFailure()
        try await manager.restore()
        try await manager.savePendingChanges()

        XCTAssertNil(manager.groupID(for: removedID))
        XCTAssertEqual(manager.groupID(for: retainedID), group.id)
        var expected = group
        expected.tabIDs = [retainedID]
        XCTAssertEqual(manager.groups, [expected, unrelated])
        let saved = await storage.snapshot
        XCTAssertEqual(saved.groups, [expected, unrelated])
    }

    func testMoveAndUngroupUpdatesLiveMembershipAndStoredIDs() async throws {
        let manager = try await createSubject()
        let first = try manager.createGroup(title: "First")
        let second = try manager.createGroup(title: "Second")
        let tab = makeTab()
        manager.registerTab(tab)
        try manager.moveTab(tab, to: first)
        try manager.moveTab(tab, to: second)
        XCTAssertEqual(tab.groupID, second)
        XCTAssertTrue(manager.tabIDs(in: first).isEmpty)
        XCTAssertEqual(manager.tabIDs(in: second), [tab.tabUUID])
        try manager.moveTab(tab, to: nil)
        XCTAssertNil(tab.groupID)
        XCTAssertTrue(manager.persistedTabIDs.isEmpty)
        XCTAssertEqual(manager.groups.count, 2)
        try await manager.savePendingChanges()
    }

    func testMoveTab_updatesRuntimeMembershipBeforeNotifyingObservers() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Group")
        let tab = makeTab()
        manager.registerTab(tab)
        let updated = expectation(description: "Runtime membership updated")
        let observer = NotificationCenter.default.addObserver(forName: TabGroupManager.didChange,
                                                              object: manager,
                                                              queue: nil) { _ in
            MainActor.assumeIsolated {
                XCTAssertEqual(tab.groupID, group)
                updated.fulfill()
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        try manager.moveTab(tab, to: group)

        await fulfillment(of: [updated], timeout: 1)
    }

    func testBulkMoveKeepsUniqueOrderedMembership() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Work")
        let first = makeTab()
        let second = makeTab(window: first.windowUUID)
        manager.registerTab(first)
        manager.registerTab(second)
        try manager.moveTabs([first, second, first], to: group)
        XCTAssertEqual(manager.tabIDs(in: group), [first.tabUUID, second.tabUUID])
        XCTAssertEqual(first.groupID, group)
        XCTAssertEqual(second.groupID, group)
        try await manager.savePendingChanges()
    }

    func testBulkMoveRejectsTabsFromDifferentWindows() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Work")
        let first = makeTab()
        let second = makeTab()
        manager.registerTab(first)
        manager.registerTab(second)
        XCTAssertThrowsError(try manager.moveTabs([first, second], to: group))
        XCTAssertTrue(manager.tabIDs(in: group).isEmpty)
        XCTAssertNil(manager.activeWindow(for: group))
        XCTAssertNil(first.groupID)
        XCTAssertNil(second.groupID)
        try await manager.savePendingChanges()
    }

    func testBulkMoveRejectsPrivateTabWithoutPartialMembershipChange() async throws {
        let manager = try await createSubject()
        let source = try manager.createGroup(title: "Source")
        let destination = try manager.createGroup(title: "Destination")
        let normalTab = makeTab()
        let privateTab = Tab(profile: MockProfile.unmanaged(), isPrivate: true, windowUUID: normalTab.windowUUID)
        manager.registerTab(normalTab)
        manager.registerTab(privateTab)
        try manager.moveTab(normalTab, to: source)

        XCTAssertThrowsError(try manager.moveTabs([normalTab, privateTab], to: destination))

        XCTAssertEqual(manager.tabIDs(in: source), [normalTab.tabUUID])
        XCTAssertTrue(manager.tabIDs(in: destination).isEmpty)
        XCTAssertEqual(normalTab.groupID, source)
        XCTAssertNil(privateTab.groupID)
        try await manager.savePendingChanges()
    }

    func testBulkMoveCannotClaimUnrestoredGroup() async throws {
        let group = TabGroup(title: "Stored", tabIDs: [UUID().uuidString])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let manager = try await createSubject(storage: storage)
        let tab = makeTab()
        manager.registerTab(tab)

        XCTAssertThrowsError(try manager.moveTabs([tab], to: group.id))

        XCTAssertEqual(manager.tabIDs(in: group.id), group.tabIDs)
        XCTAssertNil(manager.activeWindow(for: group.id))
        XCTAssertNil(tab.groupID)
        let writes = await storage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
    }

    func testGroupCanOnlyBeActiveInOneWindow() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Shared")
        let firstWindow = UUID()
        let secondWindow = UUID()
        XCTAssertEqual(try manager.openGroup(group, in: firstWindow), firstWindow)
        XCTAssertEqual(try manager.openGroup(group, in: secondWindow), firstWindow)
        XCTAssertEqual(manager.activeWindow(for: group), firstWindow)
        let tab = makeTab(window: secondWindow)
        manager.registerTab(tab)
        XCTAssertThrowsError(try manager.moveTab(tab, to: group))
        XCTAssertNil(tab.groupID)
        try await manager.savePendingChanges()
    }

    func testClosingWrongWindowDoesNotReleaseGroup() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Shared")
        let window = UUID()
        _ = try manager.openGroup(group, in: window)
        manager.closeWindow(UUID())
        XCTAssertEqual(manager.activeWindow(for: group), window)
        try await manager.savePendingChanges()
    }

    func testCloseWindowPreservesMetadataAndIDsAcrossColdLoad() async throws {
        let storage = MockTabGroupStorage()
        let manager = try await createSubject(storage: storage)
        let group = try manager.createGroup(title: "Durable", color: CodableColor(red: 0.6, green: 0.2, blue: 0.8))
        let tab = makeTab()
        manager.registerTab(tab)
        try manager.moveTab(tab, to: group)
        manager.closeWindow(tab.windowUUID)
        XCTAssertNil(manager.activeWindow(for: group))
        XCTAssertEqual(manager.groupID(for: tab.tabUUID), group)
        XCTAssertNil(tab.groupID)
        XCTAssertThrowsError(try manager.moveTab(tab, to: nil))
        try await manager.savePendingChanges()
        let restored = try await createSubject(storage: storage)
        XCTAssertNil(restored.activeWindow(for: group))
        XCTAssertEqual(restored.groups.first?.color, CodableColor(red: 0.6, green: 0.2, blue: 0.8))
        XCTAssertEqual(restored.tabIDs(in: group), [tab.tabUUID])
        XCTAssertThrowsError(try restored.openGroup(group, in: UUID()))
    }

    func testRegisterTab_withRestoredIDs_claimsHostWithoutWritingMetadata() async throws {
        let storage = MockTabGroupStorage()
        let tab = makeTab()
        let group = TabGroup(title: "Stored", tabIDs: [tab.tabUUID])
        await storage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let manager = try await createSubject(storage: storage)
        XCTAssertThrowsError(try manager.openGroup(group.id, in: UUID()))

        manager.registerTab(tab)
        manager.registerTab(tab)

        XCTAssertEqual(tab.groupID, group.id)
        XCTAssertEqual(try manager.openGroup(group.id, in: tab.windowUUID), tab.windowUUID)
        let writes = await storage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
    }

    func testRegisterTab_withUnknownInitialGroup_logsAndClearsRuntimeMembership() async throws {
        let logger = MockLogger()
        let storage = MockTabGroupStorage()
        let manager = try await createSubject(storage: storage, logger: logger)
        let tab = Tab(profile: MockProfile.unmanaged(), groupID: UUID(), windowUUID: UUID())

        manager.registerTab(tab)

        XCTAssertNil(tab.groupID)
        XCTAssertNil(manager.groupID(for: tab.tabUUID))
        XCTAssertEqual(logger.savedMessage, "Could not assign tab to group")
        XCTAssertEqual(logger.savedLevel, .warning)
        XCTAssertEqual(logger.savedCategory, .tabs)
        XCTAssertEqual(logger.savedExtra?["error"], TabGroupManager.GroupError.unknownGroup.telemetryDescription)
        let writes = await storage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
    }

    func testRegisterTab_whenStoredMembershipDiffersFromInitialGroup_preservesStoredMembership() async throws {
        let storage = MockTabGroupStorage()
        let initialGroup = TabGroup(title: "Initial")
        let tab = Tab(profile: MockProfile.unmanaged(), groupID: initialGroup.id, windowUUID: UUID())
        let storedGroup = TabGroup(title: "Stored", tabIDs: [tab.tabUUID])
        await storage.setSnapshot(TabGroupSnapshot(groups: [initialGroup, storedGroup]))
        let manager = try await createSubject(storage: storage)

        manager.registerTab(tab)

        XCTAssertEqual(tab.groupID, storedGroup.id)
        XCTAssertEqual(manager.groupID(for: tab.tabUUID), storedGroup.id)
        XCTAssertTrue(manager.tabIDs(in: initialGroup.id).isEmpty)
        let writes = await storage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
    }

    func testRegisterTab_whenRuntimeMembershipIsStale_doesNotRestoreRemovedMembership() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Group")
        let tab = makeTab()
        manager.registerTab(tab)
        try manager.moveTab(tab, to: group)
        try manager.moveTab(tab, to: nil)
        tab.groupID = group

        manager.registerTab(tab)

        XCTAssertNil(tab.groupID)
        XCTAssertNil(manager.groupID(for: tab.tabUUID))
        XCTAssertTrue(manager.tabIDs(in: group).isEmpty)
    }

    func testWindowOwnershipChanges_updateRegisteredCopiesOfTheSameTab() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Group")
        let source = makeTab()
        let destination = makeTab()
        destination.tabUUID = source.tabUUID
        manager.registerTab(source)
        manager.registerTab(destination)
        try manager.moveTab(source, to: group)
        XCTAssertEqual(source.groupID, group)
        XCTAssertNil(destination.groupID)

        manager.moveGroupsForWindowMerge([source.tabUUID], to: destination.windowUUID)

        XCTAssertNil(source.groupID)
        XCTAssertEqual(destination.groupID, group)
        XCTAssertEqual(manager.tabIDs(in: group), [source.tabUUID])
        XCTAssertThrowsError(try manager.moveTab(source, to: nil))

        manager.closeWindow(destination.windowUUID)

        XCTAssertNil(source.groupID)
        XCTAssertNil(destination.groupID)
        XCTAssertEqual(manager.groupID(for: source.tabUUID), group)

        manager.registerTab(destination)

        XCTAssertNil(source.groupID)
        XCTAssertEqual(destination.groupID, group)
        XCTAssertEqual(manager.activeWindow(for: group), destination.windowUUID)
    }

    func testDeleteExplicitlyRemovesMetadataAndMembership() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Delete")
        let tab = makeTab()
        manager.registerTab(tab)
        try manager.moveTab(tab, to: group)
        try manager.deleteGroup(group)
        XCTAssertNil(tab.groupID)
        tab.groupID = group
        manager.registerTab(tab)
        XCTAssertNil(tab.groupID)
        XCTAssertTrue(manager.groups.isEmpty)
        XCTAssertTrue(manager.persistedTabIDs.isEmpty)
        XCTAssertNil(manager.activeWindow(for: group))
        try await manager.savePendingChanges()
    }

    func testRemovingLastTabKeepsEmptyGroup() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Keep")
        let tab = makeTab()
        manager.registerTab(tab)
        try manager.moveTab(tab, to: group)
        manager.removeTab(tab.tabUUID)
        XCTAssertEqual(manager.groups.count, 1)
        XCTAssertTrue(manager.tabIDs(in: group).isEmpty)
        XCTAssertNil(tab.groupID)
        try await manager.savePendingChanges()
    }

    func testMoveTab_withPrivateOrUnregisteredTab_isRejected() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Normal")
        let privateTab = Tab(profile: MockProfile.unmanaged(), isPrivate: true, windowUUID: UUID())
        manager.registerTab(privateTab)
        XCTAssertThrowsError(try manager.moveTab(privateTab, to: group))
        XCTAssertThrowsError(try manager.moveTab(makeTab(), to: group))
        XCTAssertTrue(manager.persistedTabIDs.isEmpty)
        try await manager.savePendingChanges()
    }

    func testUnknownGroupDoesNotChangeExistingMembership() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Keep")
        let tab = makeTab()
        manager.registerTab(tab)
        try manager.moveTab(tab, to: group)
        XCTAssertThrowsError(try manager.moveTab(tab, to: UUID()))
        XCTAssertEqual(tab.groupID, group)
        try await manager.savePendingChanges()
    }

    func testSavePendingChanges_afterSaveFailure_retriesWithoutLosingLiveState() async throws {
        let storage = MockTabGroupStorage()
        let manager = try await createSubject(storage: storage)
        await storage.setFailure(save: true)
        let group = try manager.createGroup(title: "Retry")
        do {
            try await manager.savePendingChanges()
            XCTFail("Expected save failure")
        } catch {}
        XCTAssertEqual(manager.groups.first?.id, group)
        XCTAssertNotNil(manager.lastPersistenceError)
        await storage.setFailure()
        try await manager.savePendingChanges()
        let saved = await storage.snapshot
        XCTAssertEqual(saved.groups.first?.id, group)
        XCTAssertNil(manager.lastPersistenceError)
    }

    func testWritesAreSerializedAndKeepLatestSnapshot() async throws {
        let storage = MockTabGroupStorage()
        let manager = try await createSubject(storage: storage)
        await storage.suspendNextSave()
        let group = try manager.createGroup(title: "Initial")
        await storage.waitUntilSaving()
        let tab = makeTab()
        manager.registerTab(tab)
        try manager.moveTab(tab, to: group)
        try manager.updateGroup(group,
                                title: "Latest",
                                color: CodableColor(red: 0.1, green: 0.8, blue: 0.3),
                                icon: .sfSymbol("rectangle.portrait.on.rectangle.portrait.angled.fill"))
        manager.closeWindow(tab.windowUUID)
        await storage.resumeSave()
        try await manager.savePendingChanges()
        let saves = await storage.savedSnapshots
        XCTAssertEqual(saves.count, 2)
        XCTAssertEqual(saves.last?.groups.first?.title, "Latest")
        XCTAssertEqual(saves.last?.groups.first?.tabIDs, [tab.tabUUID])
    }

    func testStoredMembershipLoadsWithoutTabRecords() async throws {
        let storage = MockTabGroupStorage()
        let tabID = UUID().uuidString
        let group = TabGroup(title: "Stored", tabIDs: [tabID])
        await storage.setSnapshot(TabGroupSnapshot(groups: [group]))

        let manager = try await createSubject(storage: storage)

        XCTAssertTrue(manager.isLoaded)
        XCTAssertEqual(manager.groupID(for: tabID), group.id)
        XCTAssertEqual(manager.tabIDs(in: group.id), [tabID])
        XCTAssertNil(manager.activeWindow(for: group.id))
        let writes = await storage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
    }

    func testPrivateTabCannotRetainStoredMembership() async throws {
        let tab = Tab(profile: MockProfile.unmanaged(), isPrivate: true, windowUUID: UUID())
        let group = TabGroup(title: "Normal", tabIDs: [tab.tabUUID])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let manager = try await createSubject(storage: storage)

        manager.registerTab(tab)

        XCTAssertNil(tab.groupID)
        XCTAssertNil(manager.groupID(for: tab.tabUUID))
        XCTAssertTrue(manager.tabIDs(in: group.id).isEmpty)
        try await manager.savePendingChanges()
    }

    func testReorderingPersistsMemberOrder() async throws {
        let manager = try await createSubject()
        let group = try manager.createGroup(title: "Ordered")
        let window = UUID()
        let first = makeTab(window: window)
        let second = makeTab(window: window)
        manager.registerTab(first)
        manager.registerTab(second)
        try manager.moveTab(first, to: group)
        try manager.moveTab(second, to: group)
        manager.reorderTabs([second.tabUUID, first.tabUUID], in: window)
        XCTAssertEqual(manager.tabIDs(in: group), [second.tabUUID, first.tabUUID])
        try await manager.savePendingChanges()
    }

    func testReorderTabs_withUnloadedMembers_preservesTheirStoredIDs() async throws {
        let first = makeTab()
        let second = makeTab(window: first.windowUUID)
        let unloadedID = UUID().uuidString
        let group = TabGroup(title: "Stored", tabIDs: [first.tabUUID, unloadedID, second.tabUUID])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let manager = try await createSubject(storage: storage)
        manager.registerTab(first)
        manager.registerTab(second)

        manager.reorderTabs([second.tabUUID, first.tabUUID], in: first.windowUUID)
        try await manager.savePendingChanges()

        let expectedIDs = [second.tabUUID, first.tabUUID, unloadedID]
        XCTAssertEqual(manager.tabIDs(in: group.id), expectedIDs)
        XCTAssertEqual(manager.groupID(for: unloadedID), group.id)
        let saved = await storage.snapshot
        XCTAssertEqual(saved.groups.first?.tabIDs, expectedIDs)
    }

    func testReconcileMembership_withMissingTabRecords_removesOnlyMissingIDs() async throws {
        let firstID = UUID().uuidString
        let secondID = UUID().uuidString
        let missingID = UUID().uuidString
        let firstGroup = TabGroup(title: "First", tabIDs: [firstID, missingID])
        let secondGroup = TabGroup(title: "Second", tabIDs: [secondID])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [firstGroup, secondGroup]))
        let manager = try await createSubject(storage: storage)

        manager.reconcileMembership(with: [firstID, secondID])
        try await manager.savePendingChanges()

        XCTAssertEqual(manager.tabIDs(in: firstGroup.id), [firstID])
        XCTAssertEqual(manager.tabIDs(in: secondGroup.id), [secondID])
        XCTAssertNil(manager.groupID(for: missingID))
        XCTAssertEqual(manager.groupID(for: firstID), firstGroup.id)
        XCTAssertEqual(manager.groupID(for: secondID), secondGroup.id)
        let saved = await storage.snapshot
        XCTAssertEqual(saved.groups.map(\.tabIDs), [[firstID], [secondID]])
    }

    func testReconcileMembership_whenAllMembersAreMissing_keepsGroupAvailableToOpen() async throws {
        let group = TabGroup(title: "Stored", tabIDs: [UUID().uuidString])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let manager = try await createSubject(storage: storage)
        let window = UUID()

        manager.reconcileMembership(with: [])

        XCTAssertEqual(manager.groups.map(\.id), [group.id])
        XCTAssertTrue(manager.tabIDs(in: group.id).isEmpty)
        XCTAssertEqual(try manager.openGroup(group.id, in: window), window)
        try await manager.savePendingChanges()
    }

    func testReconcileMembership_withAllTabsPresent_doesNotWriteSnapshot() async throws {
        let tabID = UUID().uuidString
        let group = TabGroup(title: "Stored", tabIDs: [tabID])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let manager = try await createSubject(storage: storage)

        manager.reconcileMembership(with: [tabID])
        try await manager.savePendingChanges()

        XCTAssertEqual(manager.groups, [group])
        let saves = await storage.savedSnapshots
        XCTAssertTrue(saves.isEmpty)
    }

    func testReconcileMembership_beforeRestore_doesNotOverwriteStoredGroups() async throws {
        let group = TabGroup(title: "Stored", tabIDs: [UUID().uuidString])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let manager = try await createSubject(storage: storage, shouldRestore: false)

        manager.reconcileMembership(with: [])
        try await manager.restore()

        XCTAssertEqual(manager.groups, [group])
        let saves = await storage.savedSnapshots
        XCTAssertTrue(saves.isEmpty)
    }

    func testWindowMergeMovesOwnershipWithUnrestoredMemberIDs() async throws {
        let tab = makeTab()
        let group = TabGroup(title: "Stored", tabIDs: [tab.tabUUID, UUID().uuidString])
        let storage = MockTabGroupStorage()
        await storage.setSnapshot(TabGroupSnapshot(groups: [group]))
        let manager = try await createSubject(storage: storage)
        manager.registerTab(tab)
        let destination = UUID()

        manager.moveGroupsForWindowMerge([tab.tabUUID], to: destination)

        XCTAssertEqual(manager.activeWindow(for: group.id), destination)
        XCTAssertEqual(manager.tabIDs(in: group.id), group.tabIDs)
        let writes = await storage.savedSnapshots
        XCTAssertTrue(writes.isEmpty)
    }

    func testRegisterTab_doesNotRetainManager() async throws {
        let storage = MockTabGroupStorage()
        var manager: TabGroupManager? = try await createSubject(storage: storage)
        let isManagerReleased = { [weak manager] in manager == nil }
        let tab = makeTab()
        manager?.registerTab(tab)
        manager = nil
        XCTAssertTrue(isManagerReleased())
        XCTAssertNil(tab.groupID)
    }

    func testRegisterTab_doesNotRetainTab() async throws {
        let manager = try await createSubject()
        weak var weakTab: Tab?
        autoreleasepool {
            let tab = makeTab()
            weakTab = tab
            manager.registerTab(tab)
        }

        XCTAssertNil(weakTab)
    }
}

@MainActor
private final class SuspendedTabRemoval {
    let started = XCTestExpectation(description: "Saved tab removal started")
    var removedTabIDs: [TabUUID] = []
    var shouldFail = false
    private var continuation: CheckedContinuation<Void, Never>?

    enum Failure: Error {
        case save
    }

    func remove(_ tabIDs: [TabUUID]) async throws {
        removedTabIDs = tabIDs
        await withCheckedContinuation {
            continuation = $0
            started.fulfill()
        }
        if shouldFail { throw Failure.save }
    }

    func resume() {
        continuation?.resume()
        continuation = nil
    }
}
