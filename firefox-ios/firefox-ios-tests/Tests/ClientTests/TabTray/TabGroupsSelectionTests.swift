// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import XCTest

@testable import Client

@MainActor
final class TabGroupsSelectionTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { TabGroupsFeature($0) }
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testToggleSelection_outsideSelectionMode_doesNotSelectTabs() {
        let subject = createSubject()

        subject.toggleTabSelection("tab-0")
        subject.toggleSelectionOfAllTabs()

        XCTAssertTrue(subject.selectedTabIDs.isEmpty)
    }

    func testToggleSelection_ignoresTabsOutsideVisibleList() {
        let subject = createSubject()
        subject.isSelectingTabs = true

        subject.toggleTabSelection("missing-tab")
        subject.toggleTabSelection("tab-1")

        XCTAssertEqual(subject.selectedTabIDs, ["tab-1"])
    }

    func testSelectAll_onEmptyList_keepsSelectionEmpty() {
        let subject = createSubject(tabIDs: [])
        subject.isSelectingTabs = true

        subject.toggleSelectionOfAllTabs()

        XCTAssertTrue(subject.selectedTabIDs.isEmpty)
    }

    func testSelectAll_selectsVisibleTabsAndDeselectAllClearsThem() {
        let subject = createSubject()
        subject.isSelectingTabs = true

        subject.toggleSelectionOfAllTabs()
        XCTAssertEqual(subject.selectedTabIDs, ["tab-0", "tab-1", "tab-2"])

        subject.toggleSelectionOfAllTabs()
        XCTAssertTrue(subject.selectedTabIDs.isEmpty)
    }

    func testDeselectAll_withPartialSelection_clearsSelection() {
        let subject = createSubject()
        subject.isSelectingTabs = true
        subject.toggleTabSelection("tab-1")

        subject.toggleSelectionOfAllTabs()

        XCTAssertTrue(subject.selectedTabIDs.isEmpty)
    }

    func testStateUpdate_removesClosedTabsFromSelection() {
        let subject = createSubject()
        subject.isSelectingTabs = true
        subject.toggleSelectionOfAllTabs()

        subject.newState(state: makeState(tabIDs: ["tab-0", "tab-2"]))

        XCTAssertEqual(subject.selectedTabIDs, ["tab-0", "tab-2"])
        XCTAssertEqual(subject.tabsState.tabs.map(\.tabUUID), ["tab-0", "tab-2"])
    }

    func testSelectAll_withSelectedGroup_selectsOnlyGroupTabs() throws {
        let subject = createSubject()
        showGroup(in: subject, tabIDs: ["tab-1"])
        subject.isSelectingTabs = true

        subject.toggleSelectionOfAllTabs()

        XCTAssertEqual(subject.selectedTabIDs, ["tab-1"])
        XCTAssertEqual(subject.tabsState.tabs.map(\.tabUUID), ["tab-1"])
    }

    func testSelectedTabsReview_readsAndUpdatesOriginalSelection() {
        let source = createSubject()
        source.isSelectingTabs = true
        source.toggleTabSelection("tab-0")
        source.toggleTabSelection("tab-2")
        let review = createSubject()
        review.isSelectingTabs = true
        review.showsOnlySelectedTabs = true
        review.selectionProvider = { [weak source] in source?.selectedTabIDs ?? [] }
        var toggledIDs = [TabUUID]()
        review.onToggleSelection = { [weak source] tabID in
            toggledIDs.append(tabID)
            source?.toggleTabSelection(tabID)
        }
        source.onSelectionChange = { [weak source, weak review] in
            guard let source else { return }
            review?.newState(state: source.tabsState)
        }
        review.newState(state: source.tabsState)
        XCTAssertEqual(review.tabsState.tabs.map(\.tabUUID), ["tab-0", "tab-2"])

        XCTAssertFalse(review.collectionView.delegate?.collectionView?(review.collectionView,
                                                                       shouldSelectItemAt: IndexPath(item: 0, section: 0))
                       ?? true)

        XCTAssertEqual(source.selectedTabIDs, ["tab-2"])
        XCTAssertEqual(review.tabsState.tabs.map(\.tabUUID), ["tab-0", "tab-2"])
        XCTAssertTrue(review.selectedTabIDs.isEmpty)

        XCTAssertFalse(review.collectionView.delegate?.collectionView?(review.collectionView,
                                                                       shouldSelectItemAt: IndexPath(item: 1, section: 0))
                       ?? true)

        XCTAssertTrue(source.selectedTabIDs.isEmpty)
        XCTAssertEqual(review.tabsState.tabs.map(\.tabUUID), ["tab-0", "tab-2"])
        XCTAssertEqual(toggledIDs, ["tab-0", "tab-2"])
    }

    func testCollectionViewSelection_outsideSelectedTabsReview_keepsUIKitSelection() {
        let subject = createSubject()
        let indexPath = IndexPath(item: 0, section: 0)
        for (isSelecting, showsOnlySelected) in [(false, false), (true, false), (false, true)] {
            subject.isSelectingTabs = isSelecting
            subject.showsOnlySelectedTabs = showsOnlySelected

            XCTAssertTrue(subject.collectionView.delegate?.collectionView?(subject.collectionView,
                                                                           shouldSelectItemAt: indexPath) ?? true)
            XCTAssertTrue(subject.selectedTabIDs.isEmpty)
        }
        subject.isSelectingTabs = true
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        XCTAssertTrue(subject.collectionView.delegate?.collectionView?(subject.collectionView,
                                                                       shouldSelectItemAt: indexPath) ?? true)
        XCTAssertTrue(subject.selectedTabIDs.isEmpty)
    }

    func testSelectionMode_disablesDraggingImmediately() {
        let subject = createSubject()
        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)

        subject.isSelectingTabs = true

        XCTAssertFalse(subject.collectionView.dragInteractionEnabled)
    }

    func testEndingSelection_clearsCollectionViewSelectionAndAccessibilityTrait() throws {
        let subject = createSubject()
        let cell = try realizedCell(in: subject)
        let indexPath = IndexPath(item: 0, section: 0)
        subject.isSelectingTabs = true
        subject.collectionView.selectItem(at: indexPath, animated: false, scrollPosition: [])
        subject.toggleTabSelection("tab-0")
        XCTAssertTrue(cell.accessibilityTraits.contains(.selected))

        subject.isSelectingTabs = false

        XCTAssertTrue(subject.collectionView.indexPathsForSelectedItems?.isEmpty ?? true)
        XCTAssertFalse(cell.isSelected)
        XCTAssertFalse(cell.accessibilityTraits.contains(.selected))
    }

    func testGroupFilter_restoresDraggingAfterSelectionModeEnds() throws {
        let subject = createSubject()
        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)
        showGroup(in: subject, tabIDs: ["tab-1"])
        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)
        subject.isSelectingTabs = true
        XCTAssertFalse(subject.collectionView.dragInteractionEnabled)

        subject.isSelectingTabs = false

        XCTAssertEqual(subject.tabsState.tabs.map(\.tabUUID), ["tab-1"])
        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)

        subject.newState(state: makeState(tabIDs: ["tab-0", "tab-1", "tab-2"]))

        XCTAssertTrue(subject.collectionView.dragInteractionEnabled)
    }

    func testFilteredDrag_mapsDisplayedOrderToStableTabIDs() throws {
        let subject = createSubject(tabIDs: ["tab-0", "tab-1", "tab-2", "tab-3", "tab-4"])
        showGroup(in: subject, tabIDs: ["tab-1", "tab-3", "tab-4"], of: ["tab-0", "tab-1", "tab-2", "tab-3", "tab-4"])
        let context = try XCTUnwrap(subject.tabGroupDragContext)

        let moveData = subject.tabGroupMoveData(for: "tab-4", to: IndexPath(item: 0, section: 0), context: context)
        let move = try XCTUnwrap(moveData)

        XCTAssertEqual(move.originIndex, 2)
        XCTAssertEqual(move.destinationIndex, 0)
        XCTAssertEqual(move.orderedTabIDs, ["tab-4", "tab-1", "tab-3"])
        XCTAssertFalse(move.isPrivate)
        XCTAssertEqual(subject.tabsState.tabs.map(\.tabUUID), context.tabIDs)
    }

    func testFilteredDrag_keepsOriginalSlotAValidDestination() throws {
        let subject = createSubject()
        showGroup(in: subject, tabIDs: ["tab-0", "tab-2"])
        let context = try XCTUnwrap(subject.tabGroupDragContext)

        let moveData = subject.tabGroupMoveData(for: "tab-2", to: IndexPath(item: 1, section: 0), context: context)
        let move = try XCTUnwrap(moveData)

        XCTAssertEqual(move.originIndex, 1)
        XCTAssertEqual(move.destinationIndex, 1)
        XCTAssertEqual(move.orderedTabIDs, context.tabIDs)
        XCTAssertEqual(subject.tabsState.tabs.map(\.tabUUID), context.tabIDs)
    }

    func testFilteredDrag_acceptsDropAfterLastTabAndRejectsInvalidDestinationOrTab() throws {
        let subject = createSubject()
        showGroup(in: subject, tabIDs: ["tab-0", "tab-2"])
        let context = try XCTUnwrap(subject.tabGroupDragContext)

        let move = subject.tabGroupMoveData(for: "tab-0", to: IndexPath(item: 2, section: 0), context: context)

        XCTAssertEqual(move?.orderedTabIDs, ["tab-2", "tab-0"])
        for destination in [IndexPath(item: 99, section: 0), IndexPath(item: 0, section: 99)] {
            XCTAssertNil(subject.tabGroupMoveData(for: "tab-2", to: destination, context: context))
        }
        XCTAssertNil(subject.tabGroupMoveData(for: "missing", to: IndexPath(item: 0, section: 0), context: context))
        let foreignContext = TabDisplayView.TabGroupDragContext(windowUUID: UUID(),
                                                                groupID: context.groupID,
                                                                tabIDs: context.tabIDs)
        XCTAssertNil(subject.tabGroupMoveData(for: "tab-2", to: IndexPath(item: 0, section: 0), context: foreignContext))
    }

    func testFilteredDrag_rejectsDropAfterDestinationGroupOrVisibleTabsChange() throws {
        let subject = createSubject()
        let group = showGroup(in: subject, tabIDs: ["tab-0", "tab-2"])
        let context = try XCTUnwrap(subject.tabGroupDragContext)
        subject.newState(state: makeState(tabIDs: ["tab-0", "tab-1", "tab-2"]))

        XCTAssertNil(subject.tabGroupMoveData(for: "tab-2", to: IndexPath(item: 0, section: 0), context: context))

        showGroup(in: subject, tabIDs: ["tab-0"], of: ["tab-0", "tab-1"], group: group)

        XCTAssertNil(subject.tabGroupMoveData(for: "tab-0", to: IndexPath(item: 1, section: 0), context: context))
    }

    func testFilteredDrag_rejectsSelectionSheetAndFlagChanges() throws {
        let subject = createSubject()
        showGroup(in: subject, tabIDs: ["tab-0", "tab-2"])
        let context = try XCTUnwrap(subject.tabGroupDragContext)
        let destination = IndexPath(item: 0, section: 0)
        subject.isSelectingTabs = true
        XCTAssertNil(subject.tabGroupMoveData(for: "tab-2", to: destination, context: context))

        subject.isSelectingTabs = false
        subject.showsOnlySelectedTabs = true
        XCTAssertFalse(subject.collectionView.dragInteractionEnabled)
        XCTAssertNil(subject.tabGroupMoveData(for: "tab-2", to: destination, context: context))

        subject.showsOnlySelectedTabs = false
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        XCTAssertNil(subject.tabGroupMoveData(for: "tab-2", to: destination, context: context))
    }

    func testCancelledFilteredDrag_discardsContextWithoutReordering() {
        let subject = createSubject()
        showGroup(in: subject, tabIDs: ["tab-0", "tab-2"])
        let session = TabGroupTestDragSession()
        let originalIDs = subject.tabsState.tabs.map(\.tabUUID)
        let items = subject.collectionView(subject.collectionView,
                                           itemsForBeginning: session,
                                           at: IndexPath(item: 0, section: 0))
        XCTAssertEqual(items.count, 1)
        XCTAssertNotNil(session.localContext as? TabDisplayView.TabGroupDragContext)
        XCTAssertTrue(subject.collectionView(subject.collectionView,
                                             itemsForBeginning: session,
                                             at: IndexPath(item: 0, section: 99)).isEmpty)

        subject.collectionView(subject.collectionView, dragSessionDidEnd: session)

        XCTAssertNil(session.localContext)
        XCTAssertEqual(subject.tabsState.tabs.map(\.tabUUID), originalIDs)
    }

    func testFlagDisabled_keepsLegacyDragPayloadWithoutGroupContext() {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let subject = createSubject()
        let session = TabGroupTestDragSession()

        let items = subject.collectionView(subject.collectionView,
                                           itemsForBeginning: session,
                                           at: IndexPath(item: 0, section: 0))

        XCTAssertEqual((items.first?.localObject as? TabModel)?.tabUUID, "tab-0")
        XCTAssertNil(session.localContext)
    }

    func testSelectionIndicator_showsEmptyCheckedAndHiddenStates() throws {
        let subject = createSubject()
        let theme = NovaLightTheme()
        subject.applyTheme(theme: theme)
        let cell = try realizedCell(in: subject)

        subject.isSelectingTabs = true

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

        subject.toggleTabSelection("tab-0")

        XCTAssertEqual(indicator.backgroundColor, theme.colors.actionPrimary)
        XCTAssertFalse(checkmark.isHidden)
        let ring = try selectionRing(of: cell)
        XCTAssertEqual(ring.borderColor, theme.colors.actionPrimary.cgColor)
        XCTAssertEqual(ring.borderWidth, ExperimentTabCell.UX.selectedBorderWidth)

        subject.isSelectingTabs = false

        XCTAssertTrue(indicator.isHidden)
        XCTAssertEqual(ring.borderColor, theme.colors.borderPrimary.cgColor)
        XCTAssertEqual(ring.borderWidth, ExperimentTabCell.UX.unselectedBorderWidth)
    }

    func testSelectionIndicator_andRingUseSelectedGroupColor() throws {
        let subject = createSubject()
        let group = showGroup(in: subject, tabIDs: ["tab-0"])
        subject.applyTheme(theme: NovaLightTheme())
        let cell = try realizedCell(in: subject)
        let color = group.color.uiColor
        subject.isSelectingTabs = true

        subject.toggleTabSelection("tab-0")

        XCTAssertEqual(try selectionSubview("tabGroupsSelection.indicator", in: cell).backgroundColor, color)
        XCTAssertEqual(try selectionRing(of: cell).borderColor, color.cgColor)
    }

    func testSelectionIndicator_defaultGroupUsesCurrentThemeSolidColor() throws {
        let subject = createSubject()
        showGroup(in: subject, tabIDs: ["tab-0"], color: TabGroupColorPalette.defaultColor)
        subject.applyTheme(theme: NovaLightTheme())
        let cell = try realizedCell(in: subject)
        subject.isSelectingTabs = true
        subject.toggleTabSelection("tab-0")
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

    func testSelectedReview_usesSharedSelectionIndicatorAndClearBackground() throws {
        let source = createSubject()
        let theme = NovaLightTheme()
        source.applyTheme(theme: theme)
        source.isSelectingTabs = true
        source.toggleTabSelection("tab-0")
        let review = createSubject()
        review.selectionProvider = { [weak source] in source?.selectedTabIDs ?? [] }
        review.showsOnlySelectedTabs = true
        review.isSelectingTabs = true
        review.updateSelectedTabsPreview(from: source.tabsState)
        review.applyTheme(theme: theme)

        let cell = try realizedCell(in: review)
        let indicator = try selectionSubview("tabGroupsSelection.indicator", in: cell)

        XCTAssertEqual(source.collectionView.backgroundColor, theme.colors.layer1)
        XCTAssertEqual(review.collectionView.backgroundColor, .clear)
        XCTAssertEqual(indicator.backgroundColor, theme.colors.actionPrimary)
        XCTAssertFalse(try selectionSubview("tabGroupsSelection.checkmark", in: indicator).isHidden)
        XCTAssertEqual(try selectionRing(of: cell).borderColor, theme.colors.actionPrimary.cgColor)
        XCTAssertTrue(review.selectedTabIDs.isEmpty)
    }

    func testSelection_synchronizesAllSelectedCellsAndAccessibilityTraits() throws {
        let subject = createSubject()
        let cells = try (0..<3).map { try realizedCell(in: subject, at: $0) }
        subject.isSelectingTabs = true
        XCTAssertFalse(subject.collectionView.allowsMultipleSelection)

        for index in 0..<2 {
            let path = IndexPath(item: index, section: 0)
            subject.collectionView.selectItem(at: path, animated: false, scrollPosition: [])
            subject.collectionView(subject.collectionView, didSelectItemAt: path)
        }

        XCTAssertEqual(subject.selectedTabIDs, ["tab-0", "tab-1"])
        for (index, cell) in cells.enumerated() {
            XCTAssertEqual(cell.isSelected, index < 2, "Source card \(index) selection")
            XCTAssertEqual(cell.accessibilityTraits.contains(.selected), index < 2, "Source card \(index) traits")
        }
        XCTAssertFalse(subject.collectionView.allowsMultipleSelection)

        subject.isSelectingTabs = false

        for (index, cell) in cells.enumerated() {
            XCTAssertFalse(cell.isSelected, "Source card \(index) after selection ends")
            XCTAssertFalse(cell.accessibilityTraits.contains(.selected), "Source card \(index) traits after selection ends")
        }
    }

    func testSelectedReview_synchronizesProviderSelectedCellsAndTraits() throws {
        let source = createSubject()
        source.isSelectingTabs = true
        source.toggleTabSelection("tab-0")
        source.toggleTabSelection("tab-1")
        let review = createSubject()
        review.selectionProvider = { [weak source] in source?.selectedTabIDs ?? [] }
        review.showsOnlySelectedTabs = true
        review.isSelectingTabs = true
        review.updateSelectedTabsPreview(from: source.tabsState)

        let cells = try (0..<2).map { try realizedCell(in: review, at: $0) }

        for (index, cell) in cells.enumerated() {
            XCTAssertTrue(cell.isSelected, "Review card \(index) selection")
            XCTAssertTrue(cell.accessibilityTraits.contains(.selected), "Review card \(index) traits")
        }
        XCTAssertTrue(review.selectedTabIDs.isEmpty)

        review.isSelectingTabs = false

        for (index, cell) in cells.enumerated() {
            XCTAssertFalse(cell.isSelected, "Review card \(index) after selection ends")
            XCTAssertFalse(cell.accessibilityTraits.contains(.selected), "Review card \(index) traits after selection ends")
        }
        XCTAssertEqual(source.selectedTabIDs, ["tab-0", "tab-1"])
    }

    func testSelectedReview_keepsDeselectedTabsVisibleUntilReviewCloses() throws {
        let source = createSubject()
        source.isSelectingTabs = true
        ["tab-0", "tab-1", "tab-2"].forEach { source.toggleTabSelection($0) }
        let review = makeReview(of: source)

        review.toggleTabSelection("tab-1")
        review.updateSelectedTabsPreview(from: source.tabsState)

        XCTAssertEqual(source.selectedTabIDs, ["tab-0", "tab-2"])
        XCTAssertEqual(review.tabsState.tabs.map(\.tabUUID), ["tab-0", "tab-1", "tab-2"])
        XCTAssertFalse(try realizedCell(in: review, at: 1).isSelected)

        review.toggleTabSelection("tab-1")
        review.updateSelectedTabsPreview(from: source.tabsState)

        XCTAssertEqual(source.selectedTabIDs, ["tab-0", "tab-1", "tab-2"])
        XCTAssertTrue(try realizedCell(in: review, at: 1).isSelected)

        review.toggleTabSelection("tab-1")
        let reopenedReview = makeReview(of: source)

        XCTAssertEqual(reopenedReview.tabsState.tabs.map(\.tabUUID), ["tab-0", "tab-2"])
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

    func testClassicCell_selectionModeHidesAndRestoresCloseAccessibility() throws {
        let cell = TabCell(frame: .zero)
        trackForMemoryLeaks(cell)
        cell.setTabSelectionMode(false, theme: nil)
        let action = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        XCTAssertEqual(action.name, String.TabsTray.TabTrayCloseAccessibilityCustomAction)
        XCTAssertEqual(cell.accessibilityHint, String.TabsTray.TabTraySwipeToCloseAccessibilityHint)

        cell.setTabSelectionMode(true, theme: nil)

        XCTAssertNil(cell.accessibilityHint)
        XCTAssertNil(cell.accessibilityCustomActions)

        cell.setTabSelectionMode(false, theme: nil)

        XCTAssertEqual(cell.accessibilityHint, String.TabsTray.TabTraySwipeToCloseAccessibilityHint)
        XCTAssertTrue(cell.accessibilityCustomActions?.first === action)
    }

    func testExperimentCell_selectionModeHidesAndRestoresCloseAccessibility() throws {
        let cell = ExperimentTabCell(frame: .zero)
        trackForMemoryLeaks(cell)
        cell.setTabSelectionMode(false, theme: nil)
        let action = try XCTUnwrap(cell.accessibilityCustomActions?.first)
        XCTAssertEqual(action.name, String.TabsTray.TabTrayCloseAccessibilityCustomAction)
        XCTAssertEqual(cell.accessibilityHint, String.TabsTray.TabTraySwipeToCloseAccessibilityHint)

        cell.setTabSelectionMode(true, theme: nil)

        XCTAssertNil(cell.accessibilityHint)
        XCTAssertNil(cell.accessibilityCustomActions)

        cell.setTabSelectionMode(false, theme: nil)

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

    func testCells_outsideSelectionMode_haveNoSelectionIndicator() {
        let cells: [UICollectionViewCell] = [TabCell(frame: .zero), ExperimentTabCell(frame: .zero)]

        for cell in cells {
            XCTAssertNil(cell.subviews.first { $0.accessibilityIdentifier == "tabGroupsSelection.indicator" })
        }
    }

    private func makeReview(of source: TabDisplayView) -> TabDisplayView {
        let review = createSubject()
        review.selectionProvider = { [weak source] in source?.selectedTabIDs ?? [] }
        review.onToggleSelection = { [weak source] in source?.toggleTabSelection($0) }
        review.showsOnlySelectedTabs = true
        review.isSelectingTabs = true
        review.updateSelectedTabsPreview(from: source.tabsState)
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

    private func createSubject(tabIDs: [TabUUID] = ["tab-0", "tab-1", "tab-2"],
                               file: StaticString = #filePath,
                               line: UInt = #line) -> TabDisplayView {
        let state = makeState(tabIDs: tabIDs)
        let subject = TabDisplayView(panelType: .tabs,
                                     state: state,
                                     windowUUID: .XCTestDefaultUUID,
                                     tabTrayUtils: MockTabTrayUtils())
        subject.newState(state: state)
        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }

    private func makeState(tabIDs: [TabUUID]) -> TabsPanelState {
        TabsPanelState(windowUUID: .XCTestDefaultUUID)
            .copy(tabs: tabIDs.map { TabModel.emptyState(tabUUID: $0, title: $0) })
    }

    /// Shows a group holding `tabIDs` among `allTabIDs`, as the middleware reports it.
    @discardableResult
    private func showGroup(in subject: TabDisplayView,
                           tabIDs: [TabUUID],
                           of allTabIDs: [TabUUID] = ["tab-0", "tab-1", "tab-2"],
                           group: TabGroup = TabGroup(title: "Work"),
                           color: CodableColor? = nil) -> TabGroup {
        var group = group
        if let color { group.color = color }
        let tabs = allTabIDs.map { id in
            var tab = TabModel.emptyState(tabUUID: id, title: id)
            tab.groupID = tabIDs.contains(id) ? group.id : nil
            return tab
        }
        let state = makeState(tabIDs: [])
            .copy(tabs: tabs)
            .copy(tabGroups: [group])
            .copy(selectedTabGroupID: group.id)
        subject.newState(state: state)
        return group
    }
}

@MainActor
private final class TabGroupTestDragSession: NSObject, UIDragSession {
    let items: [UIDragItem] = []
    let allowsMoveOperation = true
    let isRestrictedToDraggingApplication = true
    var localContext: Any?

    func location(in view: UIView) -> CGPoint { .zero }
    func hasItemsConforming(toTypeIdentifiers typeIdentifiers: [String]) -> Bool { false }
    func canLoadObjects(ofClass aClass: NSItemProviderReading.Type) -> Bool { false }
}
