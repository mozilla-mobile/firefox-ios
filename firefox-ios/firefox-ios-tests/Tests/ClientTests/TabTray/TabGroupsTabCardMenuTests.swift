// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import XCTest

@testable import Client

final class TabGroupsTabCardMenuTests: TabManagerTestsBase {
    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: false) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @available(iOS 16.0, *)
    @MainActor
    func testContextMenu_insertsMoveAfterBookmarkAndPreservesSharedActions() throws {
        let manager = makeManager()
        let ids = manager.normalTabs.map(\.tabUUID)
        _ = try XCTUnwrap(manager.createTabGroup(name: "Work", tabIDs: [ids[1]]))
        let subject = createSubject(manager: manager)
        let bookmark = UIAction(title: .TabPeekAddToBookmarks) { _ in }
        let copy = UIAction(title: .TabPeekCopyUrl) { _ in }
        var closedTab = false
        let close = UIAction(title: .TabPeekCloseTab) { _ in closedTab = true }
        let sharedMenu = UIMenu(title: "Shared", options: .displayInline, children: [bookmark, copy, close])

        let menu = subject.tabContextMenu(sharedMenu, for: manager.normalTabs[0].tabUUID)

        XCTAssertFalse(close.attributes.contains(.destructive))
        XCTAssertEqual(menu.children.count, 4)
        XCTAssertTrue(menu.children[0] === bookmark)
        XCTAssertEqual((menu.children[1] as? UIMenu)?.title, String.TabGroups.MoveTab)
        XCTAssertTrue(menu.children[2] === copy)
        let closeCopy = try XCTUnwrap(menu.children[3] as? UIAction)
        XCTAssertEqual(closeCopy.title, close.title)
        XCTAssertTrue(closeCopy.attributes.contains(.destructive))
        closeCopy.performWithSender(nil, target: nil)
        XCTAssertTrue(closedTab)
        XCTAssertEqual(menu.title, sharedMenu.title)
        XCTAssertEqual(menu.options, sharedMenu.options)
    }

    @MainActor
    func testContextMenu_withExistingBookmark_insertsMoveAfterRemoveBookmark() throws {
        let manager = makeManager()
        let subject = createSubject(manager: manager)
        let bookmark = UIAction(title: .TabPeekRemoveBookmark) { _ in }
        let copy = UIAction(title: .TabPeekCopyUrl) { _ in }
        let close = UIAction(title: .TabPeekCloseTab) { _ in }

        let menu = subject.tabContextMenu(UIMenu(children: [bookmark, copy, close]), for: manager.normalTabs[0].tabUUID)

        XCTAssertTrue(menu.children[0] === bookmark)
        XCTAssertEqual(menu.children[1].title, String.TabGroups.MoveTabToNewGroup)
        XCTAssertTrue(menu.children[2] === copy)
        XCTAssertEqual(menu.children[3].title, close.title)
    }

    @MainActor
    func testContextMenu_withFeatureDisabled_returnsOriginalSharedMenu() throws {
        let manager = makeManager()
        let subject = createSubject(manager: manager)
        let bookmark = UIAction(title: .TabPeekAddToBookmarks) { _ in }
        let copy = UIAction(title: .TabPeekCopyUrl) { _ in }
        let close = UIAction(title: .TabPeekCloseTab) { _ in }
        let sharedMenu = UIMenu(title: "Shared", children: [bookmark, copy, close])
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        let menu = subject.tabContextMenu(sharedMenu, for: manager.normalTabs[0].tabUUID)

        XCTAssertTrue(menu === sharedMenu)
        XCTAssertEqual(menu.children.count, 3)
        XCTAssertTrue(menu.children[0] === bookmark)
        XCTAssertTrue(menu.children[1] === copy)
        XCTAssertTrue(menu.children[2] === close)
    }

    @MainActor
    func testMoveAction_withoutGroups_offersDirectCreation() throws {
        let manager = makeManager()
        let subject = createSubject(manager: manager)

        let action = try XCTUnwrap(subject.tabGroupMoveAction(for: manager.normalTabs[0].tabUUID) as? UIAction)

        XCTAssertEqual(action.title, String.TabGroups.MoveTabToNewGroup)
        let expectedImage = try XCTUnwrap(UIImage(systemName: "arrow.right")?.pngData())
        XCTAssertEqual(try XCTUnwrap(action.image?.pngData()), expectedImage)
    }

    @MainActor
    func testMoveAction_withGroups_containsCountedUngroupedDestinationAndColoredGroups() throws {
        let manager = makeManager()
        let ids = manager.normalTabs.map(\.tabUUID)
        _ = manager.createTabGroup(name: "Houses", tabIDs: [ids[0]])
        let subject = createSubject(manager: manager)

        let menu = try XCTUnwrap(subject.tabGroupMoveAction(for: ids[0]) as? UIMenu)
        let sections = menu.children.compactMap { $0 as? UIMenu }
        let actions = sections.flatMap { $0.children.compactMap { $0 as? UIAction } }

        XCTAssertEqual(menu.title, String.TabGroups.MoveTab)
        XCTAssertEqual(sections.map(\.children.count), [1, 1, 1])
        XCTAssertEqual(actions.map(\.title), [
            String(format: String.TabGroups.UngroupedTabsTitle, 2.formatted()), "Houses", String.TabGroups.NewTabGroupMenu
        ])
        XCTAssertEqual(actions[0].state, .off)
        XCTAssertEqual(actions[1].state, .on)
        let expectedPhone = try XCTUnwrap(UIImage(named: StandardImageIdentifiers.Large.deviceMobileGradient)?.pngData())
        let expectedNewGroup = try XCTUnwrap(UIImage(named: StandardImageIdentifiers.Large.newTabGroup)?.pngData())
        XCTAssertEqual(try XCTUnwrap(actions[0].image?.pngData()), expectedPhone)
        XCTAssertEqual(actions[0].image?.renderingMode, .alwaysOriginal)
        XCTAssertEqual(actions[1].image?.renderingMode, .alwaysOriginal)
        XCTAssertEqual(try XCTUnwrap(actions[2].image?.pngData()), expectedNewGroup)
    }

    @MainActor
    func testMoveAction_checksClickedTabsGroupRatherThanSelectedGroup() throws {
        let manager = makeManager()
        let ids = manager.normalTabs.map(\.tabUUID)
        _ = manager.createTabGroup(name: "First", tabIDs: [ids[0]])
        _ = manager.createTabGroup(name: "Second", tabIDs: [ids[1]])
        let subject = createSubject(manager: manager)

        let actions = try destinationActions(subject, for: ids[0])

        XCTAssertEqual(actions.first { $0.title == "First" }?.state, .on)
        XCTAssertEqual(actions.first { $0.title == "Second" }?.state, .off)
    }

    @MainActor
    func testMoveAction_withoutFeatureOrNormalTab_returnsNil() {
        let manager = makeManager()
        let id = manager.normalTabs[0].tabUUID
        let normal = createSubject(manager: manager)
        let privatePanel = createSubject(manager: manager, panelType: .privateTabs)
        let privateTab = createSubject(manager: manager, containsPrivateTabs: true)

        XCTAssertNil(privatePanel.tabGroupMoveAction(for: id))
        XCTAssertNil(privateTab.tabGroupMoveAction(for: id))
        XCTAssertNil(normal.tabGroupMoveAction(for: "missing"))

        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        XCTAssertNil(normal.tabGroupMoveAction(for: id))
    }

    @MainActor
    func testMoveAction_listsOnlyThisWindowsGroups() throws {
        let manager = makeManager()
        let ids = manager.normalTabs.map(\.tabUUID)
        _ = try XCTUnwrap(manager.createTabGroup(name: "Local", tabIDs: [ids[0]]))
        let foreign = TabGroup(title: "Other Window")
        let other = openOtherWindow(groups: [foreign], tabs: [makeTab(groupID: foreign.id)])
        _ = try XCTUnwrap(manager.tabGroupManager).createGroup(title: "Empty")
        let subject = createSubject(manager: manager)

        let actions = try destinationActions(subject, for: ids[1])

        let titles = actions.map(\.title)
        XCTAssertTrue(titles.contains("Local"))
        XCTAssertFalse(titles.contains("Other Window"))
        XCTAssertFalse(titles.contains("Empty"))
        withExtendedLifetime(other) {}
    }

    @MainActor
    func testMoveAction_withMultiWindow_disablesGroupsHeldByAnotherWindow() throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: true) }
        let manager = makeManager()
        let ids = manager.normalTabs.map(\.tabUUID)
        _ = try XCTUnwrap(manager.createTabGroup(name: "Local", tabIDs: [ids[0]]))
        let foreign = TabGroup(title: "Other Window")
        let other = openOtherWindow(groups: [foreign], tabs: [makeTab(groupID: foreign.id)])
        let subject = createSubject(manager: manager)

        let actions = try destinationActions(subject, for: ids[1])

        XCTAssertEqual(actions.first { $0.title == "Local" }?.attributes, [])
        XCTAssertEqual(actions.first { $0.title == "Other Window" }?.attributes, .disabled)
        withExtendedLifetime(other) {}
    }

    @available(iOS 16.0, *)
    @MainActor
    func testCreationAction_passesOriginalTabAndRechecksFlag() throws {
        let manager = makeManager()
        let id = manager.normalTabs[0].tabUUID
        let subject = createSubject(manager: manager)
        var createdFor: [TabUUID] = []
        subject.onCreateGroupForTab = { createdFor.append($0) }
        let action = try XCTUnwrap(subject.tabGroupMoveAction(for: id) as? UIAction)

        action.performWithSender(nil, target: nil)
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        action.performWithSender(nil, target: nil)

        XCTAssertEqual(createdFor, [id])
    }

    @available(iOS 16.0, *)
    @MainActor
    func testDestinationAction_currentGroupDoesNotMoveTab() throws {
        let manager = makeManager()
        let ids = manager.normalTabs.map(\.tabUUID)
        _ = try XCTUnwrap(manager.createTabGroup(name: "Current", tabIDs: ids))
        let subject = createSubject(manager: manager)
        let recorder = recordDispatchedActions()
        let action = try XCTUnwrap(try destinationActions(subject, for: ids[0]).first { $0.title == "Current" })

        action.performWithSender(nil, target: nil)

        XCTAssertTrue(recorder.dispatchedModernActions.isEmpty)
    }

    @available(iOS 16.0, *)
    @MainActor
    func testDestinationAction_movesOriginalTabAndRechecksFlag() throws {
        let manager = makeManager()
        let ids = manager.normalTabs.map(\.tabUUID)
        let id = ids[0]
        let destination = try XCTUnwrap(manager.createTabGroup(name: "Destination", tabIDs: [ids[1]]))
        let subject = createSubject(manager: manager)
        let recorder = recordDispatchedActions()
        let action = try XCTUnwrap(try destinationActions(subject, for: id).first { $0.title == "Destination" })

        action.performWithSender(nil, target: nil)
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        action.performWithSender(nil, target: nil)

        let moves = recorder.dispatchedModernActions.compactMap { action -> (TabUUID, TabGroupID?)? in
            guard case .moveTab(let tabID, let groupID) = action as? TabGroupsAction else { return nil }
            return (tabID, groupID)
        }
        XCTAssertEqual(moves.map(\.0), [id])
        XCTAssertEqual(moves.map(\.1), [destination])
    }

    @MainActor
    func testSelectionMode_disablesCardGroupMenuAndSwipeClosure() throws {
        let manager = makeManager()
        let subject = createSubject(manager: manager)
        let animator = SwipeAnimator(animatingView: UIView())

        XCTAssertTrue(subject.swipeAnimatorIsAnimateAwayEnabled(animator))

        subject.isSelectingTabs = true

        XCTAssertNil(subject.tabGroupMoveAction(for: manager.normalTabs[0].tabUUID))
        XCTAssertFalse(subject.swipeAnimatorIsAnimateAwayEnabled(animator))
    }

    @MainActor
    private func destinationActions(_ subject: TabDisplayView, for tabID: TabUUID) throws -> [UIAction] {
        let menu = try XCTUnwrap(subject.tabGroupMoveAction(for: tabID) as? UIMenu)
        return menu.children.compactMap { $0 as? UIMenu }.flatMap { $0.children.compactMap { $0 as? UIAction } }
    }

    @MainActor
    private func makeManager() -> TabManagerImplementation {
        let groups = TabGroupManager()
        groups.load([])
        return createSubject(tabs: generateTabs(count: 3), groupManager: groups)
    }

    /// Records the actions sent to the store until the test ends.
    @MainActor
    private func recordDispatchedActions() -> MockStoreForMiddleware<AppState> {
        let recorder = MockStoreForMiddleware(state: AppState())
        StoreTestUtilityHelper.setupStore(with: recorder)
        addTeardownBlock { @MainActor in StoreTestUtilityHelper.resetStore() }
        return recorder
    }

    /// A tab card grid showing `manager`'s normal tabs and tab groups, as `TabManagerMiddleware` reports them.
    @MainActor
    private func createSubject(manager: TabManagerImplementation,
                               panelType: TabTrayPanelType = .tabs,
                               containsPrivateTabs: Bool = false,
                               file: StaticString = #filePath,
                               line: UInt = #line) -> TabDisplayView {
        let tabs = manager.normalTabs.map { tab in
            var model = TabModel.emptyState(tabUUID: tab.tabUUID, title: tab.tabUUID, isPrivate: containsPrivateTabs)
            model.groupID = manager.tabGroupID(of: tab)
            return model
        }
        let state = TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: panelType == .privateTabs)
            .copy(tabs: tabs)
            .copy(tabGroups: manager.tabGroups)
            .copy(selectedTabGroupID: manager.selectedTabGroupID)
            .copy(otherWindowTabGroupIDs: Set(manager.tabGroupsHeldByOtherWindows.map(\.group.id)))
        let subject = TabDisplayView(panelType: panelType,
                                     state: state,
                                     windowUUID: .XCTestDefaultUUID,
                                     tabTrayUtils: MockTabTrayUtils())
        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }
}
