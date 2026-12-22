// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

@testable import Client

@MainActor
final class BrowserViewControllerConstraintTests: BrowserViewControllerConstraintTestsBase {
    // MARK: - Container View Existence Tests

    func test_containerViews_existInHierarchy() {
        let subject = createSubject()
        XCTAssertNotNil(subject.header)
        XCTAssertNotNil(subject.overKeyboardContainer)
        XCTAssertNotNil(subject.bottomContainer)
    }

    func test_containerViews_addedToViewHierarchy() {
        let subject = createSubject()
        XCTAssertNotNil(subject.header.superview)
        XCTAssertNotNil(subject.overKeyboardContainer.superview)
        XCTAssertNotNil(subject.bottomContainer.superview)
    }

    // MARK: - Bottom Container Constraints Tests

    func test_bottomContainer_hasConstraint() {
        let subject = createSubject()
        let hasLeading = hasConstraint(for: subject.bottomContainer,
                                       attribute: .leading,
                                       relatedTo: subject.view)
        let hasTrailing = hasConstraint(for: subject.bottomContainer,
                                        attribute: .trailing,
                                        relatedTo: subject.view)
        let hasBottom = hasConstraint(for: subject.bottomContainer,
                                      attribute: .bottom,
                                      relatedTo: subject.view)
        XCTAssertTrue(hasLeading)
        XCTAssertTrue(hasTrailing)
        XCTAssertTrue(hasBottom)
    }

    // MARK: - OverKeyboard Container Constraints Tests

    func test_overKeyboardContainer_hasConstraints() {
        let subject = createSubject()
        let hasLeading = hasConstraint(for: subject.overKeyboardContainer,
                                       attribute: .leading,
                                       relatedTo: subject.view)
        let hasTrailing = hasConstraint(for: subject.overKeyboardContainer,
                                        attribute: .trailing,
                                        relatedTo: subject.view)

        // Search for sibling constraint between overKeyboardContainer and bottomContainer
        let hasBottom = hasConstraintBetween(firstView: subject.overKeyboardContainer,
                                             firstAttribute: .bottom,
                                             secondView: subject.bottomContainer,
                                             secondAttribute: .top,
                                             in: subject.view)

        XCTAssertTrue(hasLeading)
        XCTAssertTrue(hasTrailing)
        XCTAssertTrue(hasBottom)
    }

    // MARK: - Header Constraints Tests

    func test_header_hasHorizontalConstraint_BottomToolbar() {
        let subject = createSubject()

        // Height constraints are stored on the view itself, not the parent
        let heightConstraint = subject.header.constraints.first {
            $0.firstAttribute == .height
        }

        XCTAssertNotNil(heightConstraint)
        XCTAssertEqual(heightConstraint?.constant, 0)
    }

    func test_header_hasHorizontalConstraint_TopToolbar() {
        let subject = createSubject(isBottomSearchBar: false)

        let hasLeading = hasConstraint(for: subject.header,
                                       attribute: .leading,
                                       relatedTo: subject.view)

        let hasTrailing = hasConstraint(for: subject.header,
                                        attribute: .trailing,
                                        relatedTo: subject.view)
        let hasTop = subject.header.constraints.contains { $0.firstAttribute == .top } ||
        subject.view.constraints.contains {
            ($0.firstItem === subject.header && $0.firstAttribute == .top) ||
            ($0.secondItem === subject.header && $0.secondAttribute == .top)
        }

        XCTAssertTrue(hasLeading)
        XCTAssertTrue(hasTrailing)
        XCTAssertTrue(hasTop)
    }

    // MARK: - Constraint Count Baseline Tests

    func test_bottomContainer_TopToolbar_constraintCount() {
        let subject = createSubject(isBottomSearchBar: false)
        // Record baseline constraint count for future comparison
        let constraintsCount = countRelevantConstraints(for: subject.bottomContainer)

        XCTAssertEqual(constraintsCount, 3)
    }

    func test_bottomContainer_bottomToolbar_constraintCount() {
        let subject = createSubject()
        // Record baseline constraint count for future comparison
        let constraintsCount = countRelevantConstraints(for: subject.bottomContainer)

        XCTAssertEqual(constraintsCount, 3)
    }

    func test_overKeyboardContainer_topToolbar_constraintCount() {
        let subject = createSubject(isBottomSearchBar: false)
        // Record baseline constraint count for future comparison
        let constraintsCount = countRelevantConstraints(for: subject.overKeyboardContainer)

        XCTAssertEqual(constraintsCount, 1)
    }

    func test_overKeyboardContainer_bottomToolbar_constraintCount() {
        let subject = createSubject()
        // Record baseline constraint count for future comparison
        let constraintsCount = countRelevantConstraints(for: subject.overKeyboardContainer)

        XCTAssertEqual(constraintsCount, 3)
    }

    func test_header_topToolbar_constraintCount() {
        let subject = createSubject(isBottomSearchBar: false)
        // Record baseline constraint count for future comparison
        let constraintsCount = countRelevantConstraints(for: subject.header)

        XCTAssertEqual(constraintsCount, 3)
    }

    func test_header_bottomToolbar_constraintCount() {
        let subject = createSubject()
        // Record baseline constraint count for future comparison
        let constraintsCount = countRelevantConstraints(for: subject.header)

        XCTAssertEqual(constraintsCount, 1)
    }

    // MARK: - Constraint Activation Tests

    func test_allConstraints_areActive() {
        let subject = createSubject()
        let bottomConstraints = subject.bottomContainer.constraints
        let overKeyboardConstraints = subject.overKeyboardContainer.constraints
        let headerConstraints = subject.header.constraints

        let allConstraints = bottomConstraints + overKeyboardConstraints + headerConstraints
        let activeConstraints = allConstraints.filter { $0.isActive }

        XCTAssertEqual(allConstraints.count, activeConstraints.count)
    }

    // MARK: - Frame/Layout Verification Tests

    func test_bottomContainer_isAtBottomOfScreen() {
        let subject = createSubject(isBottomSearchBar: false)
        subject.view.layoutIfNeeded()

        let bottomContainer = subject.bottomContainer
        let viewBottom = subject.view.bounds.maxY
        let containerBottom = bottomContainer.frame.maxY

        XCTAssertEqual(containerBottom, viewBottom, accuracy: 1.0)
    }

    func test_overKeyboardContainer_isAboveBottomContainer() {
        let subject = createSubject()
        subject.view.layoutIfNeeded()

        let overKeyboard = subject.overKeyboardContainer
        let bottomContainer = subject.bottomContainer

        // Verifies that the constraint between overKeyboardContainer and bottomContainer
        // produces the correct layout (no gap, no overlap).
        // Bottom edge of overKeyboard should exactly touch top edge of bottomContainer
        XCTAssertEqual(overKeyboard.frame.maxY, bottomContainer.frame.minY, accuracy: 1.0)
    }

    func test_containerViews_spanFullWidth() {
        let subject = createSubject()
        subject.view.layoutIfNeeded()

        let viewWidth = subject.view.bounds.width

        XCTAssertEqual(subject.bottomContainer.frame.width, viewWidth, accuracy: 1.0)
        XCTAssertEqual(subject.overKeyboardContainer.frame.width, viewWidth, accuracy: 1.0)
        XCTAssertEqual(subject.header.frame.width, viewWidth, accuracy: 1.0)
    }

    // MARK: - Height Constraint Tests

    func test_overKeyboardContainer_hasHeightConstraint() {
        let subject = createSubject(isBottomSearchBar: false)

        let overKeyboard = subject.overKeyboardContainer
        let hasHeightConstraint = overKeyboard.constraints.contains {
            $0.firstAttribute == .height || $0.secondAttribute == .height
        }

        XCTAssertTrue(hasHeightConstraint)
    }

    // MARK: - Additional Container Tests

    func test_bottomContentStackView_existsInHierarchy() {
        let subject = createSubject()

        XCTAssertNotNil(subject.bottomContentStackView)
        XCTAssertNotNil(subject.bottomContentStackView.superview)
    }

    func test_updateContentContainerTopConstraint_keepsSearchControllerAboveHomepage() throws {
        setupNimbusHomepagePinnedHeaderTesting(isEnabled: true)
        let subject = createSubject()
        let searchController = createSearchController()
        let homepage = MockHomepageContentViewController()

        subject.searchController = searchController
        subject.view.addSubview(searchController.view)
        defer {
            searchController.view.removeFromSuperview()
            subject.searchController = nil
        }
        subject.contentContainer.update(content: homepage)
        subject.updateContentContainerTopConstraint()

        let searchIndex = try XCTUnwrap(subject.view.subviews.firstIndex(of: searchController.view))
        let contentIndex = try XCTUnwrap(subject.view.subviews.firstIndex(of: subject.contentContainer))
        XCTAssertGreaterThan(searchIndex, contentIndex)
    }

    func test_showSearchController_bottomToolbar_extendsUnderStatusBar() throws {
        let subject = createSubject(isBottomSearchBar: true)
        let searchController = createSearchController()
        subject.searchController = searchController
        defer { subject.destroySearchController() }

        subject.showSearchController()

        let topConstraint = try XCTUnwrap(searchControllerTopConstraint(in: subject, searchView: searchController.view))
        XCTAssertTrue(topConstraint.secondItem === subject.view)
        XCTAssertEqual(topConstraint.secondAttribute, .top)
    }

    func test_showThenHideSearchController_bottomToolbar_keepsViewOrder() {
        let subject = createSubject(isBottomSearchBar: true)
        let searchController = createSearchController()
        subject.searchController = searchController
        defer { subject.destroySearchController() }
        let subviewsBefore = subject.view.subviews

        subject.showSearchController()
        subject.hideSearchController()

        XCTAssertEqual(subject.view.subviews, subviewsBefore)
    }

    func test_showSearchController_topToolbar_startsBelowHeader() throws {
        let subject = createSubject(isBottomSearchBar: false)
        let searchController = createSearchController()
        subject.searchController = searchController
        defer { subject.destroySearchController() }

        subject.showSearchController()

        let topConstraint = try XCTUnwrap(searchControllerTopConstraint(in: subject, searchView: searchController.view))
        XCTAssertTrue(topConstraint.secondItem === subject.header)
        XCTAssertEqual(topConstraint.secondAttribute, .bottom)
    }

    func test_searchBarPositionDidChange_toTop_whileShowingSearch_movesSearchBelowHeader() throws {
        // Rotating an iPhone to landscape moves the bottom address bar to the top.
        let subject = createSubject(isBottomSearchBar: true)
        let searchController = createSearchController()
        subject.searchController = searchController
        defer { subject.destroySearchController() }
        subject.showSearchController()

        subject.searchBarPositionDidChange(newSearchBarPosition: .top)

        let topConstraint = try XCTUnwrap(searchControllerTopConstraint(in: subject, searchView: searchController.view))
        XCTAssertTrue(topConstraint.secondItem === subject.header)
        XCTAssertEqual(topConstraint.secondAttribute, .bottom)
        drainMainQueue()
    }

    func test_searchBarPositionDidChange_toBottom_whileShowingSearch_extendsSearchUnderStatusBar() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("traitOverrides requires iOS 17+")
        }
        // Rotating an iPhone back to portrait moves the address bar to the bottom again.
        let subject = createSubject(isBottomSearchBar: false)
        setDuoClosedTraits(on: subject)
        let searchController = createSearchController()
        subject.searchController = searchController
        defer { subject.destroySearchController() }
        subject.showSearchController()

        subject.searchBarPositionDidChange(newSearchBarPosition: .bottom)

        let topConstraint = try XCTUnwrap(searchControllerTopConstraint(in: subject, searchView: searchController.view))
        XCTAssertTrue(topConstraint.secondItem === subject.view)
        XCTAssertEqual(topConstraint.secondAttribute, .top)
        drainMainQueue()
    }

    func test_readerModeBar_hasConstraintsWhenPresent() {
        let subject = createSubject()

        // ReaderModeBar is optional, but when present should have constraints
        if let readerModeBar = subject.readerModeBar {
            XCTAssertNotNil(readerModeBar.superview)
            XCTAssertGreaterThan(readerModeBar.constraints.count, 0)
        }
    }

    // MARK: - Keyboard Spacer Tests

    /// The keyboard spacer is what fills the gap left by the keyboard while the address bar is in
    /// edit mode. If it survives the keyboard being dismissed, the user is left with dead space
    /// below the address bar, so these cover its full add/replace/remove lifecycle.
    func test_addKeyboardSpacer_addsSpacerWithRequestedHeight() throws {
        let subject = createSubject()

        subject.overKeyboardContainer.addKeyboardSpacer(spacerHeight: 300)

        let spacer = try XCTUnwrap(keyboardSpacer(in: subject.overKeyboardContainer))
        XCTAssertEqual(heightConstraintConstant(of: spacer), 300)
    }

    func test_removeKeyboardSpacer_removesSpacerFromHierarchy() {
        let subject = createSubject()
        subject.overKeyboardContainer.addKeyboardSpacer(spacerHeight: 300)

        subject.overKeyboardContainer.removeKeyboardSpacer()

        // Both checks matter: removeArrangedSubview() alone would leave the view in `subviews`
        // still holding its height constraint.
        XCTAssertNil(keyboardSpacer(in: subject.overKeyboardContainer))
        XCTAssertFalse(subject.overKeyboardContainer.subviews.contains { isKeyboardSpacer($0) })
    }

    /// `keyboardWillChange` fires repeatedly while the keyboard frame animates, so the spacer gets
    /// added many times per dismissal. Stacking them would multiply the dead space.
    func test_addKeyboardSpacerTwice_doesNotStackSpacers() {
        let subject = createSubject()

        subject.overKeyboardContainer.addKeyboardSpacer(spacerHeight: 300)
        subject.overKeyboardContainer.addKeyboardSpacer(spacerHeight: 300)

        let spacers = subject.overKeyboardContainer.arrangedSubviews.filter { isKeyboardSpacer($0) }
        XCTAssertEqual(spacers.count, 1)
    }

    func test_addKeyboardSpacer_withNewHeight_replacesHeightConstraint() throws {
        let subject = createSubject()

        subject.overKeyboardContainer.addKeyboardSpacer(spacerHeight: 300)
        subject.overKeyboardContainer.addKeyboardSpacer(spacerHeight: 120)

        let spacer = try XCTUnwrap(keyboardSpacer(in: subject.overKeyboardContainer))
        let heightConstraints = spacer.constraints.filter {
            $0.firstAttribute == .height && $0.secondItem == nil
        }
        XCTAssertEqual(heightConstraints.count, 1, "A stale height constraint would conflict with the new one")
        XCTAssertEqual(heightConstraints.first?.constant, 120)
    }

    /// `keyboardWillHide` can arrive without a matching show (for example after a rotation), and the
    /// removal must stay a no-op rather than trip over missing state.
    func test_removeKeyboardSpacer_whenNoSpacerAdded_doesNothing() {
        let subject = createSubject()
        let arrangedCountBefore = subject.overKeyboardContainer.arrangedSubviews.count

        subject.overKeyboardContainer.removeKeyboardSpacer()

        XCTAssertEqual(subject.overKeyboardContainer.arrangedSubviews.count, arrangedCountBefore)
    }

    func test_addThenRemoveKeyboardSpacer_leavesNoResidualHeight() {
        let subject = createSubject()
        let heightBefore = containerHeight(of: subject)

        subject.overKeyboardContainer.addKeyboardSpacer(spacerHeight: 300)
        let heightWithSpacer = containerHeight(of: subject)
        subject.overKeyboardContainer.removeKeyboardSpacer()
        let heightAfter = containerHeight(of: subject)

        XCTAssertGreaterThan(heightWithSpacer, heightBefore, "The spacer should grow the container")
        XCTAssertEqual(heightAfter, heightBefore, accuracy: 1.0)
    }

    // MARK: - Constraint Priority Tests

    func test_bottomContainer_hasRequiredPriorityConstraints() {
        let subject = createSubject()

        // Important structural constraints should be required priority
        let bottomConstraints = subject.view.constraints.filter {
            $0.firstItem === subject.bottomContainer || $0.secondItem === subject.bottomContainer
        }

        let requiredConstraints = bottomConstraints.filter {
            $0.priority == .required
        }

        XCTAssertGreaterThan(requiredConstraints.count, 0)
    }

    // MARK: - Search Bar Position Tests

    func test_searchBarPositionDidChange_toBottom_whenDuoExpanded_keepsAddressBarInHeader() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("traitOverrides requires iOS 17+")
        }
        let subject = createSubject(isBottomSearchBar: false)
        setDuoExpandedTraits(on: subject)

        subject.searchBarPositionDidChange(newSearchBarPosition: .bottom)

        XCTAssertFalse(subject.isBottomSearchBar)
        XCTAssertTrue(subject.addressToolbarContainer.superview === subject.header)
        drainMainQueue()
    }

    func test_searchBarPositionDidChange_toBottom_whenNotDuoExpanded_movesAddressBarToBottom() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("traitOverrides requires iOS 17+")
        }
        let subject = createSubject(isBottomSearchBar: false)
        setDuoClosedTraits(on: subject)

        subject.searchBarPositionDidChange(newSearchBarPosition: .bottom)

        XCTAssertTrue(subject.isBottomSearchBar)
        XCTAssertTrue(subject.addressToolbarContainer.superview === subject.overKeyboardContainer)
        drainMainQueue()
    }

    // MARK: - Progress Bar Placement Tests

    func test_viewDidLayoutSubviews_withTabStripBelowAddressBar_anchorsProgressBarBelowTabStrip() throws {
        let subject = createSubject(isBottomSearchBar: false)
        let topTabsViewController = TopTabsViewController(tabManager: tabManager, profile: profile)
        let addressIndex = try XCTUnwrap(subject.header.arrangedSubviews.firstIndex(of: subject.addressToolbarContainer))
        subject.header.insertArrangedSubview(topTabsViewController.view, at: addressIndex + 1)
        subject.topTabsViewController = topTabsViewController

        subject.view.setNeedsLayout()
        subject.view.layoutIfNeeded()

        let isAnchoredBelowTabStrip = subject.header.constraints.contains {
            $0.isActive &&
            $0.firstItem is GradientProgressBar &&
            $0.firstAttribute == .top &&
            $0.secondItem === topTabsViewController.view &&
            $0.secondAttribute == .bottom
        }
        XCTAssertTrue(isAnchoredBelowTabStrip)
    }

    // MARK: - Helper Methods

    @available(iOS 17.0, *)
    private func setDuoExpandedTraits(on subject: BrowserViewController) {
        subject.traitOverrides.userInterfaceIdiom = .phone
        subject.traitOverrides.horizontalSizeClass = .regular
        subject.traitOverrides.verticalSizeClass = .regular
        subject.updateTraitsIfNeeded()
    }

    @available(iOS 17.0, *)
    private func setDuoClosedTraits(on subject: BrowserViewController) {
        subject.traitOverrides.userInterfaceIdiom = .phone
        subject.traitOverrides.horizontalSizeClass = .compact
        subject.traitOverrides.verticalSizeClass = .regular
        subject.updateTraitsIfNeeded()
    }

    /// Lets trait change work that `BrowserViewController` queues on the main queue finish,
    /// so it releases the subject before the memory leak check runs.
    private func drainMainQueue() {
        let drained = expectation(description: "Main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 1)
    }

    private func isKeyboardSpacer(_ view: UIView) -> Bool {
        view.accessibilityIdentifier == AccessibilityIdentifiers.Browser.keyboardSpacer
    }

    private func keyboardSpacer(in container: BaseAlphaStackView) -> UIView? {
        container.arrangedSubviews.first { isKeyboardSpacer($0) }
    }

    private func heightConstraintConstant(of view: UIView) -> CGFloat? {
        view.constraints.first { $0.firstAttribute == .height && $0.secondItem == nil }?.constant
    }

    private func containerHeight(of subject: BrowserViewController) -> CGFloat {
        subject.view.layoutIfNeeded()
        return subject.overKeyboardContainer.frame.height
    }

    /// Check if a view has a constraint with the given attribute related to another view
    private func hasConstraint(for view: UIView,
                               attribute: NSLayoutConstraint.Attribute,
                               relatedTo relatedView: UIView) -> Bool {
        // Check view's own constraints
        let hasInOwnConstraints = view.constraints.contains { constraint in
            (constraint.firstAttribute == attribute && constraint.secondItem === relatedView) ||
            (constraint.secondAttribute == attribute && constraint.firstItem === relatedView)
        }

        // Check superview's constraints (where most constraints actually live)
        let hasInSuperviewConstraints = view.superview?.constraints.contains { constraint in
            ((constraint.firstItem === view && constraint.firstAttribute == attribute) ||
             (constraint.secondItem === view && constraint.secondAttribute == attribute))
        } ?? false

        return hasInOwnConstraints || hasInSuperviewConstraints
    }

    private func countRelevantConstraints(for view: UIView) -> Int {
        let relevantConstraints = view.constraints.filter {
            [.leading, .trailing, .bottom, .height].contains($0.firstAttribute)
        }
        return relevantConstraints.count
    }

    private func searchControllerTopConstraint(in subject: BrowserViewController,
                                               searchView: UIView) -> NSLayoutConstraint? {
        return subject.view.constraints.first {
            $0.isActive && $0.firstItem === searchView && $0.firstAttribute == .top
        }
    }

    private func createSearchController() -> SearchViewController {
        let searchEnginesManager = SearchEnginesManager(
            prefs: profile.prefs,
            files: profile.files,
            engineProvider: MockSearchEngineProvider()
        )
        let searchTelemetry = SearchTelemetry(tabManager: MockTabManager(),
                                              gleanWrapper: MockGleanWrapper(),
                                              searchEnginesManager: MockSearchEnginesManager())
        let searchViewModel = SearchViewModel(
            isPrivate: false,
            isBottomSearchBar: false,
            profile: profile,
            model: searchEnginesManager,
            tabManager: tabManager,
            trendingSearchClient: MockTrendingSearchClient(),
            recentSearchProvider: MockRecentSearchProvider(),
            searchTelemetry: searchTelemetry
        )
        return SearchViewController(
            profile: profile,
            viewModel: searchViewModel,
            tabManager: tabManager
        )
    }

    /// Check if two sibling views are connected by a constraint
    /// Example: overKeyboard.bottom connects to bottomContainer.top
    private func hasConstraintBetween(firstView: UIView,
                                      firstAttribute: NSLayoutConstraint.Attribute,
                                      secondView: UIView,
                                      secondAttribute: NSLayoutConstraint.Attribute,
                                      in containerView: UIView) -> Bool {
        return containerView.constraints.contains { constraint in
            // Check: firstView.firstAttribute = secondView.secondAttribute
            (constraint.firstItem === firstView &&
             constraint.firstAttribute == firstAttribute &&
             constraint.secondItem === secondView &&
             constraint.secondAttribute == secondAttribute) ||
            // Check reverse: secondView.secondAttribute = firstView.firstAttribute
            (constraint.firstItem === secondView &&
             constraint.firstAttribute == secondAttribute &&
             constraint.secondItem === firstView &&
             constraint.secondAttribute == firstAttribute)
        }
    }
}

private final class MockHomepageContentViewController: UIViewController, ContentContainable {
    var contentType: ContentType { .homepage }
}
