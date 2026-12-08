// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest
@testable import Client

/// Tab group requests for a group that another open window holds, applied by `TabManagerMiddleware`.
final class TabGroupsMultiWindowTests: TabManagerTestsBase {
    @MainActor private let windows = WindowManagerImplementation()

    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: true) }
        await MainActor.run {
            StoreTestUtilityHelper.setupStore(with: MockStoreForMiddleware(state: AppState()))
        }
    }

    override func tearDown() async throws {
        await MainActor.run { StoreTestUtilityHelper.resetStore() }
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @MainActor
    func testSelectingAnotherWindowsGroup_showsItThereAndActivatesThatWindow() throws {
        let windows = try makeWindows()
        let (requester, host, groupID) = (windows.requester, windows.host, windows.groupID)
        let hostGroupTab = try XCTUnwrap(host.normalTabs.first { $0.groupID == groupID })
        let requesterTab = requester.selectedTab
        let activator = RecordingWindowActivator()

        apply(.selectTabGroup(groupID), from: requester, activator: activator)

        XCTAssertEqual(activator.activatedWindows, [host.windowUUID])
        XCTAssertEqual(host.selectedTabGroupID, groupID)
        XCTAssertTrue(host.selectedTab === hostGroupTab)
        XCTAssertNil(requester.selectedTabGroupID)
        XCTAssertTrue(requester.selectedTab === requesterTab)
    }

    @MainActor
    func testSelectingAnotherWindowsGroup_whileThatWindowIsPrivate_keepsItsPrivateTabs() throws {
        let windows = try makeWindows(hostIsPrivate: true)
        let (requester, host, groupID) = (windows.requester, windows.host, windows.groupID)
        let privateTab = host.selectedTab
        let activator = RecordingWindowActivator()

        apply(.selectTabGroup(groupID), from: requester, activator: activator)

        XCTAssertEqual(activator.activatedWindows, [host.windowUUID])
        XCTAssertTrue(host.selectedTab === privateTab)
        XCTAssertEqual(host.privateTabs.count, 1)
    }

    @MainActor
    func testSelectingAnotherWindowsGroup_withoutMultiWindow_staysInThisWindow() throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: false) }
        let windows = try makeWindows()
        let (requester, host, groupID) = (windows.requester, windows.host, windows.groupID)
        let hostTab = host.selectedTab
        let activator = RecordingWindowActivator()

        apply(.selectTabGroup(groupID), from: requester, activator: activator)

        XCTAssertTrue(activator.activatedWindows.isEmpty)
        XCTAssertNil(requester.selectedTabGroupID)
        XCTAssertNil(host.selectedTabGroupID)
        XCTAssertTrue(host.selectedTab === hostTab)
    }

    @MainActor
    func testOpeningLinkInAnotherWindowsGroup_addsItThereAndActivatesThatWindow() throws {
        let windows = try makeWindows()
        let (requester, host, groupID) = (windows.requester, windows.host, windows.groupID)
        let requesterTabs = requester.normalTabs.map(\.tabUUID)
        let url = try XCTUnwrap(URL(string: "https://example.com/other-window-link"))
        let activator = RecordingWindowActivator()

        apply(.openURLInTabGroup(url, groupID: groupID), from: requester, activator: activator)

        let link = try XCTUnwrap(host.selectedTab)
        XCTAssertEqual(link.groupID, groupID)
        XCTAssertEqual(host.normalTabs.filter { $0.groupID == groupID }.count, 2)
        XCTAssertEqual(host.selectedTabGroupID, groupID)
        XCTAssertEqual(requester.normalTabs.map(\.tabUUID), requesterTabs)
        XCTAssertEqual(activator.activatedWindows, [host.windowUUID])
    }

    @MainActor
    func testOpeningLinkInAnotherWindowsGroup_whileThatWindowIsPrivate_addsItWithoutLeavingPrivateBrowsing() throws {
        let windows = try makeWindows(hostIsPrivate: true)
        let (requester, host, groupID) = (windows.requester, windows.host, windows.groupID)
        let privateTab = host.selectedTab
        let url = try XCTUnwrap(URL(string: "https://example.com/private-window-link"))
        let activator = RecordingWindowActivator()

        apply(.openURLInTabGroup(url, groupID: groupID), from: requester, activator: activator)

        XCTAssertTrue(host.selectedTab === privateTab)
        XCTAssertEqual(host.privateTabs.count, 1)
        XCTAssertEqual(host.normalTabs.filter { $0.groupID == groupID }.count, 2)
        XCTAssertEqual(activator.activatedWindows, [host.windowUUID])
    }

    // MARK: - Helpers

    /// Two registered windows: the requester, browsing an ungrouped tab, and the host, holding a group with one tab
    /// while it browses an ungrouped or a private tab.
    @MainActor
    private func makeWindows(hostIsPrivate: Bool = false) throws -> Windows {
        let requester = createSubject(groupManager: loadedGroupManager())
        requester.selectTab(requester.addTab(zombie: true))
        let hostGroups = loadedGroupManager()
        let host = createSubject(windowUUID: UUID(), groupManager: hostGroups)
        let groupID = try hostGroups.createGroup(title: "Other Window")
        host.addTab(zombie: true, groupID: groupID)
        host.selectTab(host.addTab(zombie: true, isPrivate: hostIsPrivate))
        for manager in [requester, host] {
            registerWindow(manager)
            windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: manager), uuid: manager.windowUUID)
        }
        return Windows(requester: requester, host: host, groupID: groupID)
    }

    private struct Windows {
        let requester: TabManagerImplementation
        let host: TabManagerImplementation
        let groupID: TabGroupID
    }

    @MainActor
    private func loadedGroupManager() -> TabGroupManager {
        let groups = TabGroupManager()
        groups.load([])
        return groups
    }

    @MainActor
    private func apply(_ action: TabGroupsAction, from manager: TabManager, activator: RecordingWindowActivator) {
        TabManagerMiddleware(windowManager: windows, windowActivator: activator)
            .modernProvider(AppState(), action, manager.windowUUID)
    }
}

@MainActor
final class RecordingWindowActivator: TabGroupsWindowActivating {
    private(set) var activatedWindows: [WindowUUID] = []

    func activateWindow(_ windowUUID: WindowUUID) {
        activatedWindows.append(windowUUID)
    }
}
