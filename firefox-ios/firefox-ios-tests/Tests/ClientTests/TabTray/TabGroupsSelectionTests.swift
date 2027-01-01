// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import XCTest

@testable import Client

@MainActor
final class TabGroupsSelectionTests: XCTestCase, StoreTestUtility {
    var mockStore: MockStoreForMiddleware<AppState>!

    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        setupStore()
    }

    override func tearDown() async throws {
        resetStore()
        FxNimbus.shared.features.tabGroupsFeature.with { TabGroupsFeature($0) }
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testTap_inSelectionMode_dispatchesToggleInsteadOfOpeningTheTab() {
        let subject = createSubject(state: makeState(isSelectingTabs: true))

        subject.collectionView(subject.collectionView, didSelectItemAt: IndexPath(item: 1, section: 0))

        XCTAssertEqual(mockStore.dispatchedModernActions.last as? TabSelectionAction, .toggleTab("tab-1"))
        XCTAssertTrue(mockStore.dispatchedActions.isEmpty)
    }

    func testTap_outsideSelectionMode_opensTheTab() throws {
        let subject = createSubject()

        subject.collectionView(subject.collectionView, didSelectItemAt: IndexPath(item: 1, section: 0))

        let action = try XCTUnwrap(mockStore.dispatchedActions.last as? TabPanelViewAction)
        XCTAssertEqual(action.actionType as? TabPanelViewActionType, .selectTab)
        XCTAssertEqual(action.tabUUID, "tab-1")
        XCTAssertFalse(mockStore.dispatchedModernActions.contains { $0 is TabSelectionAction })
    }

    func testCollectionViewSelection_outsideSelectedTabsReview_keepsUIKitSelection() {
        let indexPath = IndexPath(item: 0, section: 0)
        for (isSelecting, showsOnlySelected) in [(false, false), (true, false), (false, true)] {
            let subject = createSubject(state: makeState(isSelectingTabs: isSelecting))
            subject.showsOnlySelectedTabs = showsOnlySelected

            XCTAssertTrue(subject.collectionView(subject.collectionView, shouldSelectItemAt: indexPath))
        }
        let review = makeReview(from: makeState(isSelectingTabs: true, selectedTabIDs: ["tab-0"]))
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        XCTAssertTrue(review.collectionView(review.collectionView, shouldSelectItemAt: indexPath))
        XCTAssertTrue(mockStore.dispatchedModernActions.isEmpty)
    }

    func testSelectionMode_disablesDraggingImmediately() {
        let subject = createSubject()
        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)

        subject.newState(state: makeState(isSelectingTabs: true))

        XCTAssertFalse(subject.collectionView.dragInteractionEnabled)
    }

    func testGroupFilter_restoresDraggingAfterSelectionModeEnds() {
        let subject = createSubject()
        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)
        let groupState = showGroup(TabGroup(title: "Work"), tabIDs: ["tab-1"], in: makeState())
        subject.newState(state: groupState)
        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)
        subject.newState(state: groupState.copy(isSelectingTabs: true))
        XCTAssertFalse(subject.collectionView.dragInteractionEnabled)

        subject.newState(state: groupState)

        XCTAssertEqual(subject.tabsState.tabs.map(\.tabUUID), ["tab-1"])
        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)

        subject.newState(state: makeState())

        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)
    }

    func testSelectedTabsReview_disablesDragging() {
        let review = makeReview(from: makeState(isSelectingTabs: true, selectedTabIDs: ["tab-0"]))

        review.updateDisplayedTabs(from: makeState(selectedTabIDs: ["tab-0"]))

        XCTAssertFalse(review.collectionView.dragInteractionEnabled)
    }

    func testSelectionIndicator_showsEmptyCheckedAndHiddenStates() throws {
        let subject = createSubject()
        let theme = NovaLightTheme()
        subject.applyTheme(theme: theme)
        let cell = try realizedCell(in: subject)

        subject.newState(state: makeState(isSelectingTabs: true))

        let indicator = try selectionSubview("tabGroupsSelection.indicator", in: cell)
        let checkmark = try selectionSubview("tabGroupsSelection.checkmark", in: indicator)
        XCTAssertFalse(indicator.isHidden)
        XCTAssertEqual(indicator.backgroundColor, .clear)
        XCTAssertEqual(indicator.layer.borderColor, UIColor.white.cgColor)
        XCTAssertEqual(indicator.layer.shadowColor, theme.colors.shadowStrong.cgColor)
        XCTAssertGreaterThan(indicator.layer.shadowOpacity, 0)
        XCTAssertGreaterThan(indicator.layer.shadowRadius, 0)
        XCTAssertTrue(checkmark.isHidden)
        XCTAssertFalse(indicator.isUserInteractionEnabled)

        subject.newState(state: makeState(isSelectingTabs: true, selectedTabIDs: ["tab-0"]))

        XCTAssertEqual(indicator.backgroundColor, theme.colors.actionPrimary)
        XCTAssertFalse(checkmark.isHidden)
        let ring = try selectionRing(of: cell)
        XCTAssertEqual(ring.borderColor, theme.colors.actionPrimary.cgColor)
        XCTAssertEqual(ring.borderWidth, ExperimentTabCell.UX.selectedBorderWidth)

        subject.newState(state: makeState())

        XCTAssertTrue(indicator.isHidden)
        XCTAssertEqual(ring.borderColor, theme.colors.borderPrimary.cgColor)
        XCTAssertEqual(ring.borderWidth, ExperimentTabCell.UX.unselectedBorderWidth)
    }

    func testSelectionIndicator_andRingUseSelectedGroupColor() throws {
        let subject = createSubject()
        let group = TabGroup(title: "Work")
        let groupState = showGroup(group, tabIDs: ["tab-0"], in: makeState())
        subject.newState(state: groupState)
        subject.applyTheme(theme: NovaLightTheme())
        let cell = try realizedCell(in: subject)
        let color = group.color.uiColor

        subject.newState(state: groupState.copy(isSelectingTabs: true).copy(selectedTabIDs: ["tab-0"]))

        XCTAssertEqual(try selectionSubview("tabGroupsSelection.indicator", in: cell).backgroundColor, color)
        XCTAssertEqual(try selectionRing(of: cell).borderColor, color.cgColor)
    }

    func testSelectedGroupColorChange_updatesVisibleCards() throws {
        let subject = createSubject()
        var group = TabGroup(title: "Work")
        let groupState = showGroup(group, tabIDs: ["tab-0"], in: makeState())
            .copy(isSelectingTabs: true)
            .copy(selectedTabIDs: ["tab-0"])
        subject.newState(state: groupState)
        subject.applyTheme(theme: NovaLightTheme())
        let cell = try realizedCell(in: subject)
        group.color = CodableColor(red: 0.9, green: 0.2, blue: 0.2)

        subject.newState(state: groupState.copy(tabGroups: [group]))

        XCTAssertEqual(try selectionRing(of: cell).borderColor, group.color.uiColor.cgColor)
    }

    func testSelectionIndicator_defaultGroupUsesCurrentThemeSolidColor() throws {
        let subject = createSubject()
        var group = TabGroup(title: "Work")
        group.color = TabGroupColorPalette.defaultColor
        let groupState = showGroup(group, tabIDs: ["tab-0"], in: makeState())
        subject.newState(state: groupState)
        subject.applyTheme(theme: NovaLightTheme())
        let cell = try realizedCell(in: subject)
        subject.newState(state: groupState.copy(isSelectingTabs: true).copy(selectedTabIDs: ["tab-0"]))
        let themes: [any Theme] = [NovaLightTheme(), NovaDarkTheme()]
        for theme in themes {
            subject.applyTheme(theme: theme)

            let indicator = try selectionSubview("tabGroupsSelection.indicator", in: cell)
            let checkmark = try XCTUnwrap(selectionSubview("tabGroupsSelection.checkmark", in: indicator) as? UIImageView)
            XCTAssertEqual(indicator.backgroundColor, theme.colors.tabGroupNoColor)
            XCTAssertEqual(checkmark.tintColor, theme.colors.iconPrimary)
            XCTAssertEqual(try selectionRing(of: cell).borderColor, theme.colors.iconSecondary.cgColor)
        }
    }

    func testSelectedReview_usesSharedIndicatorAndSynchronizesSelectedCells() throws {
        let theme = NovaLightTheme()
        let source = createSubject()
        source.applyTheme(theme: theme)
        let selectingState = makeState(isSelectingTabs: true, selectedTabIDs: ["tab-0", "tab-1"])
        let review = makeReview(from: selectingState)
        review.applyTheme(theme: theme)

        let cells = try (0..<2).map { try realizedCell(in: review, at: $0) }
        let indicator = try selectionSubview("tabGroupsSelection.indicator", in: cells[0])

        XCTAssertEqual(source.collectionView.backgroundColor, theme.colors.layer1)
        XCTAssertEqual(review.collectionView.backgroundColor, .clear)
        XCTAssertEqual(indicator.backgroundColor, theme.colors.actionPrimary)
        XCTAssertFalse(try selectionSubview("tabGroupsSelection.checkmark", in: indicator).isHidden)
        XCTAssertEqual(try selectionRing(of: cells[0]).borderColor, theme.colors.actionPrimary.cgColor)
        for (index, cell) in cells.enumerated() {
            XCTAssertTrue(cell.isSelected, "Review card \(index) selection")
            XCTAssertTrue(cell.accessibilityTraits.contains(.selected), "Review card \(index) traits")
        }

        review.updateDisplayedTabs(from: makeState())

        for (index, cell) in cells.enumerated() {
            XCTAssertFalse(cell.isSelected, "Review card \(index) after selection ends")
            XCTAssertFalse(cell.accessibilityTraits.contains(.selected), "Review card \(index) traits after selection ends")
        }
    }

    func testSelectedReview_tapDispatchesToggleAndKeepsDeselectedTabsVisibleUntilReviewCloses() throws {
        let review = makeReview(from: makeState(isSelectingTabs: true, selectedTabIDs: ["tab-0", "tab-1", "tab-2"]))

        XCTAssertFalse(review.collectionView(review.collectionView, shouldSelectItemAt: IndexPath(item: 1, section: 0)))
        XCTAssertEqual(mockStore.dispatchedModernActions.last as? TabSelectionAction, .toggleTab("tab-1"))

        review.updateDisplayedTabs(from: makeState(isSelectingTabs: true, selectedTabIDs: ["tab-0", "tab-2"]))

        XCTAssertEqual(review.tabsState.tabs.map(\.tabUUID), ["tab-0", "tab-1", "tab-2"])
        XCTAssertFalse(try realizedCell(in: review, at: 1).isSelected)

        review.updateDisplayedTabs(from: makeState(isSelectingTabs: true, selectedTabIDs: ["tab-0", "tab-1", "tab-2"]))

        XCTAssertTrue(try realizedCell(in: review, at: 1).isSelected)

        let reopenedReview = makeReview(from: makeState(isSelectingTabs: true, selectedTabIDs: ["tab-0", "tab-2"]))

        XCTAssertEqual(reopenedReview.tabsState.tabs.map(\.tabUUID), ["tab-0", "tab-2"])
    }

    func testSelection_synchronizesAllSelectedCellsAndAccessibilityTraits() throws {
        let subject = createSubject()
        let cells = try (0..<3).map { try realizedCell(in: subject, at: $0) }
        subject.newState(state: makeState(isSelectingTabs: true))
        for index in 0..<2 {
            let indexPath = IndexPath(item: index, section: 0)
            subject.collectionView.selectItem(at: indexPath, animated: false, scrollPosition: [])
            subject.collectionView(subject.collectionView, didSelectItemAt: indexPath)
        }
        XCTAssertTrue(subject.collectionView.indexPathsForSelectedItems?.isEmpty ?? true)

        subject.newState(state: makeState(isSelectingTabs: true, selectedTabIDs: ["tab-0", "tab-1"]))

        for (index, cell) in cells.enumerated() {
            XCTAssertEqual(cell.isSelected, index < 2, "Card \(index) selection")
            XCTAssertEqual(cell.accessibilityTraits.contains(.selected), index < 2, "Card \(index) traits")
        }
        XCTAssertFalse(subject.collectionView.allowsMultipleSelection)

        subject.newState(state: makeState())

        XCTAssertTrue(subject.collectionView.indexPathsForSelectedItems?.isEmpty ?? true)
        for (index, cell) in cells.enumerated() {
            XCTAssertFalse(cell.isSelected, "Card \(index) after selection ends")
            XCTAssertFalse(cell.accessibilityTraits.contains(.selected), "Card \(index) traits after selection ends")
        }
    }

    func testNormalMode_keepsExistingUIKitSelectionWithoutBulkIndicator() throws {
        let subject = createSubject()
        let cell = try realizedCell(in: subject)
        cell.isSelected = true
        let originalTraits = cell.accessibilityTraits

        subject.applyTheme(theme: NovaLightTheme())

        XCTAssertTrue(cell.isSelected)
        XCTAssertEqual(cell.accessibilityTraits, originalTraits)
        XCTAssertNil(cell.subviews.first { $0.accessibilityIdentifier == "tabGroupsSelection.indicator" })
    }

    func testCells_selectionModeHidesAndRestoresCloseAccessibility() throws {
        let classicCell = TabCell(frame: .zero)
        let experimentCell = ExperimentTabCell(frame: .zero)

        try assertSelectionModeHidesCloseAccessibility(of: classicCell) {
            classicCell.setTabSelectionMode($0, theme: nil)
        }
        try assertSelectionModeHidesCloseAccessibility(of: experimentCell) {
            experimentCell.setTabSelectionMode($0, theme: nil)
        }
    }

    private func assertSelectionModeHidesCloseAccessibility(of cell: UICollectionViewCell,
                                                            setSelectionMode: (Bool) -> Void) throws {
        trackForMemoryLeaks(cell)
        setSelectionMode(false)
        let action = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        XCTAssertEqual(action.name, String.TabsTray.TabTrayCloseAccessibilityCustomAction)
        XCTAssertEqual(cell.accessibilityHint, String.TabsTray.TabTraySwipeToCloseAccessibilityHint)

        setSelectionMode(true)

        XCTAssertNil(cell.accessibilityHint)
        XCTAssertNil(cell.accessibilityCustomActions)

        setSelectionMode(false)

        XCTAssertEqual(cell.accessibilityHint, String.TabsTray.TabTraySwipeToCloseAccessibilityHint)
        XCTAssertTrue(cell.accessibilityCustomActions?.first === action)
    }

    func testClassicCell_drawsTheSelectionRingWithItsBorder() throws {
        let cell = TabCell(frame: CGRect(x: 0, y: 0, width: 160, height: 200))
        trackForMemoryLeaks(cell)
        let theme = NovaLightTheme()
        let style = TabSelectionStyle(ringColor: .red, fillColor: .blue, checkmarkColor: .white, shadowColor: .black)

        cell.setTabSelectionMode(true, isSelected: true, style: style, theme: theme)

        let indicator = try selectionSubview("tabGroupsSelection.indicator", in: cell)
        XCTAssertEqual(cell.layer.borderColor, UIColor.red.cgColor)
        XCTAssertEqual(cell.layer.borderWidth, TabCell.UX.borderWidth)
        XCTAssertFalse(indicator.isHidden)
        XCTAssertEqual(indicator.backgroundColor, .blue)
        XCTAssertTrue(cell.isSelected)
        XCTAssertTrue(cell.accessibilityTraits.contains(.selected))

        cell.setTabSelectionMode(false, isSelected: true, style: style, theme: theme)

        XCTAssertEqual(cell.layer.borderWidth, 0)
        XCTAssertTrue(indicator.isHidden)
        XCTAssertFalse(cell.isSelected)
        XCTAssertFalse(cell.accessibilityTraits.contains(.selected))
    }

    func testCells_inSelectionMode_hideTheCloseButton() throws {
        let cells: [UICollectionViewCell] = [TabCell(frame: .zero), ExperimentTabCell(frame: .zero)]
        for cell in cells {
            trackForMemoryLeaks(cell)
            let closeButton = try XCTUnwrap(firstButton(in: cell))
            XCTAssertFalse(closeButton.isHidden)

            setTabSelectionMode(true, on: cell)
            XCTAssertTrue(closeButton.isHidden, "\(type(of: cell)) close button while selecting")

            setTabSelectionMode(false, on: cell)
            XCTAssertFalse(closeButton.isHidden, "\(type(of: cell)) close button after selecting")
        }
    }

    func testCells_reuse_clearsTheSelectedAccessibilityTrait() {
        let cells: [UICollectionViewCell] = [TabCell(frame: .zero), ExperimentTabCell(frame: .zero)]
        for cell in cells {
            trackForMemoryLeaks(cell)
            setTabSelectionMode(true, on: cell)
            XCTAssertTrue(cell.accessibilityTraits.contains(.selected))

            cell.prepareForReuse()

            XCTAssertFalse(cell.accessibilityTraits.contains(.selected), "\(type(of: cell)) traits after reuse")
        }
    }

    func testCells_outsideSelectionMode_haveNoSelectionIndicator() {
        let cells: [UICollectionViewCell] = [TabCell(frame: .zero), ExperimentTabCell(frame: .zero)]

        for cell in cells {
            XCTAssertNil(cell.subviews.first { $0.accessibilityIdentifier == "tabGroupsSelection.indicator" })
        }
    }

    // MARK: - StoreTestUtility

    func setupAppState() -> AppState {
        return AppState()
    }

    // MARK: - Helpers

    private func makeReview(from state: TabsPanelState,
                            file: StaticString = #filePath,
                            line: UInt = #line) -> TabDisplayView {
        let review = TabDisplayView(panelType: .tabs,
                                    state: state,
                                    windowUUID: .XCTestDefaultUUID,
                                    tabTrayUtils: MockTabTrayUtils())
        review.showsOnlySelectedTabs = true
        review.updateDisplayedTabs(from: state)
        trackForMemoryLeaks(review, file: file, line: line)
        return review
    }

    private func realizedCell(in subject: TabDisplayView, at index: Int = 0) throws -> UICollectionViewCell {
        subject.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        subject.layoutIfNeeded()
        subject.collectionView.layoutIfNeeded()
        return try XCTUnwrap(subject.collectionView.cellForItem(at: IndexPath(item: index, section: 0)))
    }

    private func selectionSubview(_ identifier: String, in view: UIView) throws -> UIView {
        try XCTUnwrap(view.subviews.first { $0.accessibilityIdentifier == identifier })
    }

    /// The selection ring is the border the experiment cell already draws around its card.
    private func selectionRing(of cell: UICollectionViewCell) throws -> CALayer {
        try XCTUnwrap(cell as? ExperimentTabCell).backgroundHolder.layer
    }

    /// The close button is the only button in a tab cell.
    private func firstButton(in view: UIView) -> UIButton? {
        for subview in view.subviews {
            if let button = subview as? UIButton { return button }
            if let button = firstButton(in: subview) { return button }
        }
        return nil
    }

    private func setTabSelectionMode(_ isSelectingTabs: Bool, on cell: UICollectionViewCell) {
        let theme = NovaLightTheme()
        if let cell = cell as? TabCell {
            cell.setTabSelectionMode(isSelectingTabs, isSelected: true, theme: theme)
        } else if let cell = cell as? ExperimentTabCell {
            cell.setTabSelectionMode(isSelectingTabs, isSelected: true, theme: theme)
        }
    }

    private func createSubject(state: TabsPanelState? = nil,
                               file: StaticString = #filePath,
                               line: UInt = #line) -> TabDisplayView {
        let state = state ?? makeState()
        let subject = TabDisplayView(panelType: .tabs,
                                     state: state,
                                     windowUUID: .XCTestDefaultUUID,
                                     tabTrayUtils: MockTabTrayUtils())
        subject.newState(state: state)
        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }

    private func makeState(isSelectingTabs: Bool = false, selectedTabIDs: Set<TabUUID> = []) -> TabsPanelState {
        let tabIDs: [TabUUID] = ["tab-0", "tab-1", "tab-2"]
        return TabsPanelState(windowUUID: .XCTestDefaultUUID)
            .copy(tabs: tabIDs.map { TabModel.emptyState(tabUUID: $0, title: $0) })
            .copy(isSelectingTabs: isSelectingTabs)
            .copy(selectedTabIDs: selectedTabIDs)
    }

    /// Puts the given tabs in the group and shows that group.
    private func showGroup(_ group: TabGroup, tabIDs: [TabUUID], in state: TabsPanelState) -> TabsPanelState {
        let tabs = state.tabs.map { tab in
            var tab = tab
            tab.groupID = tabIDs.contains(tab.tabUUID) ? group.id : nil
            return tab
        }
        return state
            .copy(tabs: tabs)
            .copy(tabGroups: [group])
            .copy(selectedTabGroupID: group.id)
    }
}
