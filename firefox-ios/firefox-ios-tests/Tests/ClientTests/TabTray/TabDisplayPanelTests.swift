// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest
import TabDataStore

@testable import Client
final class TabDisplayPanelTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        await DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    @MainActor
    func testIsPrivateTabsEmpty() {
        let subject = createSubject(isPrivateMode: true,
                                    emptyTabs: true)

        XCTAssertTrue(subject.tabsState.isPrivateTabsEmpty)
    }

    @MainActor
    func testIsPrivateTabsNotEmpty() {
        let subject = createSubject(isPrivateMode: true,
                                    emptyTabs: false)

        XCTAssertFalse(subject.tabsState.isPrivateTabsEmpty)
    }

    @MainActor
    func testNormalPanelShowsOnlySelectedGroupTabs() {
        let subject = createSubject(isPrivateMode: false, emptyTabs: true)
        let ids = (0..<2).map { _ in UUID().uuidString }

        subject.newState(state: groupedState(tabIDs: ids, groupTabIDs: [ids[0]]))

        XCTAssertEqual(subject.tabDisplayView.tabsState.tabs.map(\.tabUUID), [ids[0]])
    }

    @MainActor
    func testGroupScrollTarget_scrollsToTheTabAmongTheShownTabs() {
        let subject = createSubject(isPrivateMode: false, emptyTabs: true)
        subject.view.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        let ids = (0..<40).map { _ in UUID().uuidString }
        let groupTabIDs = ids.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element)
        let state = groupedState(tabIDs: ids, groupTabIDs: groupTabIDs)
        subject.newState(state: state)
        subject.view.layoutIfNeeded()

        subject.newState(state: state.copy(scrollState: .init(toIndex: ids.count - 2, withAnimation: false)))
        let scrolled = expectation(description: "The scroll runs on the next main queue turn")
        DispatchQueue.main.async { scrolled.fulfill() }
        wait(for: [scrolled], timeout: 1)
        subject.view.layoutIfNeeded()

        let visibleRows = subject.tabDisplayView.collectionView.indexPathsForVisibleItems.map(\.row)
        XCTAssertTrue(visibleRows.contains(groupTabIDs.count - 1))
    }

    private func groupedState(tabIDs: [TabUUID], groupTabIDs: [TabUUID]) -> TabsPanelState {
        let group = TabGroup(title: "Work")
        let tabs = tabIDs.map { id in
            var tab = TabModel.emptyState(tabUUID: id, title: id)
            tab.groupID = groupTabIDs.contains(id) ? group.id : nil
            return tab
        }
        return TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: false)
            .copy(tabs: tabs)
            .copy(tabGroups: [group])
            .copy(selectedTabGroupID: group.id)
    }

    // MARK: - Private
    @MainActor
    private func createSubject(isPrivateMode: Bool,
                               emptyTabs: Bool,
                               file: StaticString = #filePath,
                               line: UInt = #line) -> TabDisplayPanelViewController {
        let subjectState = createSubjectState(isPrivateMode: isPrivateMode,
                                              emptyTabs: emptyTabs)
        let delegate = MockTabDisplayViewDragAndDropInteraction()
        let subject = TabDisplayPanelViewController(isPrivateMode: isPrivateMode,
                                                    windowUUID: .XCTestDefaultUUID,
                                                    dragAndDropDelegate: delegate)
        subject.newState(state: subjectState)

        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }

    private func createSubjectState(isPrivateMode: Bool,
                                    emptyTabs: Bool) -> TabsPanelState {
        let tabs = createTabs(emptyTabs)
        return TabsPanelState(windowUUID: .XCTestDefaultUUID, isPrivateMode: isPrivateMode)
            .copy(tabs: tabs)
    }

    private func createTabs(_ emptyTabs: Bool) -> [TabModel] {
        guard !emptyTabs else { return [TabModel]() }

        var tabs = [TabModel]()
        for index in 0...2 {
            let tabModel = TabModel.emptyState(tabUUID: "UUID", title: "Tab \(index)")
            tabs.append(tabModel)
        }
        return tabs
    }
}
