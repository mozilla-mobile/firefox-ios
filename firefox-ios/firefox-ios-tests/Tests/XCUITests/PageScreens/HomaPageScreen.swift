// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/
import Shared
import XCTest

/// What the Tracker Blocker module shows: the pill, the weekly panel's counts, and how much of each category row
/// its bar's colour covers, or nil for a row that isn't fully on screen, as a bar off screen reads as empty.
struct TrackerBlockerValues {
    let pill: Int
    let weekly: Int
    let lifetime: Int
    let categories: [Int]
    let barFills: [Double?]
}

@MainActor
final class HomePageScreen {
    private let app: XCUIApplication
    private let sel: HomePageSelectorsSet
    private let topSitesSel: TopSitesSelectorsSet
    private let jumpBackInSel: JumpBackInSelectorsSet

    private var collection: XCUIElement { sel.COLLECTION_VIEW.element(in: app) }
    private var tabsButton: XCUIElement { sel.TABS_BUTTON.element(in: app) }
    private var homeLogo: XCUIElement { sel.HOME_LOGO.element(in: app) }
    private var privHomepageTitle: XCUIElement { sel.PRIVATE_HOME_TITLE.element(in: app) }
    private var trackerBlockerPill: XCUIElement { sel.TRACKER_BLOCKER_PILL.element(in: app) }
    private var quickAnswersButton: XCUIElement { sel.QUICK_ANSWERS_BUTTON.element(in: app) }
    private var quickAnswersTipTitle: XCUIElement { sel.QUICK_ANSWERS_TIP_TITLE.element(in: app) }

    init(
        app: XCUIApplication,
        selectors: HomePageSelectorsSet = HomePageSelectors(),
        topSitesSelectors: TopSitesSelectorsSet = TopSitesSelectors(),
        jumpBackInSelectors: JumpBackInSelectorsSet = JumpBackInSelectors()
    ) {
        self.app = app
        self.sel = selectors
        self.topSitesSel = topSitesSelectors
        self.jumpBackInSel = jumpBackInSelectors
    }

    func swipeToCustomizeHomeOption() {
        if UIDevice.current.userInterfaceIdiom != .pad {
            BaseTestCase().mozWaitForElementToExist(collection)
            collection.swipeUp()
            collection.swipeUp()
        }
    }

    func assertTabsButtonExists() {
        BaseTestCase().mozWaitForElementToExist(tabsButton)
    }

    func waitUntilTabsButtonHittable(timeout: TimeInterval = 2.0) {
        BaseTestCase().mozWaitElementHittable(element: tabsButton, timeout: timeout)
    }

    func assertHomepageIsDisplayed() {
        BaseTestCase().waitForElementsToExist([collection, homeLogo])
    }

    /// Hittable rather than existing, so it also proves nothing is presented over Firefox Home.
    func assertQuickAnswersButtonIsHittable(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitElementHittable(element: quickAnswersButton, timeout: timeout)
    }

    /// The tip shows once, on iOS 17+, and its popover keeps the button from being hit until closed.
    func dismissQuickAnswersTipIfPresented() {
        ToolbarScreen(app: app).dismissTipIfPresented(titled: quickAnswersTipTitle)
    }

    func tapQuickAnswersButton() {
        BaseTestCase().mozWaitElementHittable(element: quickAnswersButton, timeout: TIMEOUT)
        quickAnswersButton.tap()
    }

    func assertHomeLogoExists() {
        BaseTestCase().mozWaitForElementToExist(homeLogo)
    }

    func assertPrivateHomeTitleExists() {
        BaseTestCase().mozWaitForElementToExist(privHomepageTitle)
    }

    func privateHomeTitleExists(timeout: TimeInterval = TIMEOUT) -> Bool {
        BaseTestCase().mozWaitForElementToExist(privHomepageTitle, timeout: timeout, failOnTimeout: false)
    }

    func validateHomeLogoPosition(isPrivate: Bool = false) {
        if !isPrivate {
            XCTAssertTrue(homeLogo.isAbove(
                element: topSitesSel.TOP_SITE_ITEM_CELL.element(in: app).firstMatch),
                          "Firefox Home logo should be above the top sites section")
        } else {
            XCTAssertTrue(homeLogo.isAbove(
                element: privHomepageTitle),
                          "Firefox Home logo should be above the home page title in private mode")
        }
    }

    func validateHomePageLogo(isPrivate: Bool) {
        assertHomeLogoExists()
        validateHomeLogoPosition(isPrivate: isPrivate)
    }

    func assertTrackerBlockerPillDoesNotExist(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToNotExist(trackerBlockerPill, timeout: timeout)
    }

    /// Reads the lifetime count from the pill label, e.g. "Trackers Blocked: 6". Fails when no count is shown.
    private func trackerBlockerCount(timeout: TimeInterval = TIMEOUT) -> Int {
        let prefix = String(format: .FirefoxHomepage.TrackerBlocker.TrackersBlockedTemp, "")
        return number(in: trackerBlockerPill, after: prefix, timeout: timeout)
    }

    /// Asserts the pill shows a count of at least `minimum` and returns it.
    @discardableResult
    func assertTrackerBlockerCount(atLeast minimum: Int, timeout: TimeInterval = TIMEOUT) -> Int {
        let count = trackerBlockerCount(timeout: timeout)
        XCTAssertGreaterThanOrEqual(count, minimum, "The Tracker Blocker pill count is lower than expected")
        return count
    }

    /// `breakdown` explains how `expected` was computed, and is added to the failure message.
    func assertTrackerBlockerCount(equals expected: Int, breakdown: String = "", timeout: TimeInterval = TIMEOUT) {
        let count = trackerBlockerCount(timeout: timeout)
        XCTAssertEqual(count, expected, "The Tracker Blocker pill count is not the expected total. \(breakdown)")
    }

    /// Reads the pill and the weekly panel, then asserts the pill shows the footer's lifetime total, which the
    /// weekly count can't exceed. With `previous`, also asserts that each total grew by `blocked`. Leaves the panel open.
    @discardableResult
    func assertTrackerBlockerTotals(
        previous: TrackerBlockerValues? = nil,
        increasedBy blocked: Int = 0
    ) -> TrackerBlockerValues {
        let current = recordTrackerBlockerValues()
        XCTAssertEqual(current.pill, current.lifetime, "The pill should show the lifetime total from the footer chip")
        XCTAssertLessThanOrEqual(current.weekly, current.lifetime, "The weekly count should not exceed the lifetime total")
        if let previous {
            XCTAssertEqual(current.pill, previous.pill + blocked, "The pill should grow by the trackers just blocked")
            assertPanelTotalsGrew(from: previous, to: current, by: blocked)
        }
        return current
    }

    /// Reads the large count, which VoiceOver reads as "Trackers blocked this week: 6".
    private func trackerBlockerWeeklyCount(timeout: TimeInterval = TIMEOUT) -> Int {
        let prefix = String(format: .PrivacyDashboard.HeaderLabelAccessibilityLabel, "")
        return number(in: sel.TRACKER_BLOCKER_SHEET_WEEKLY_COUNT.element(in: app), after: prefix, timeout: timeout)
    }

    /// Reads the lifetime count the footer chip starts with, e.g. "5,305 since 2/13/2026 🎉".
    private func trackerBlockerLifetimeTotal(timeout: TimeInterval = TIMEOUT) -> Int {
        return number(in: sel.TRACKER_BLOCKER_SHEET_TOTAL.element(in: app), after: "", timeout: timeout)
    }

    /// Reads the pill, then opens the weekly panel and records its values, leaving it open.
    func recordTrackerBlockerValues() -> TrackerBlockerValues {
        let pill = trackerBlockerCount()
        tapTrackerBlockerPill()
        let rows = categoryRows
        BaseTestCase().waitForElementsToExist(rows)
        return TrackerBlockerValues(
            pill: pill,
            weekly: trackerBlockerWeeklyCount(),
            lifetime: trackerBlockerLifetimeTotal(),
            categories: zip(rows, trackerBlockerCategoryTitles).map { row, title in
                let prefix = String(format: .PrivacyDashboard.CategoryAccessibilityLabel, title, "")
                return number(in: row, after: prefix, timeout: TIMEOUT)
            },
            barFills: rows.map { row in
                isFullyOnScreen(row) ? row.saturatedPixelRatio() : nil
            }
        )
    }

    /// Opens the weekly panel and asserts it shows fresh values: the weekly total and the lifetime chip grew by
    /// `blocked`, each category by its `blockedByCategory` count, and every bar was redrawn against the new total.
    func assertTrackerBlockerPanelRefreshed(
        from previous: TrackerBlockerValues,
        blocked: Int,
        blockedByCategory: [Int]
    ) {
        let current = recordTrackerBlockerValues()
        assertPanelTotalsGrew(from: previous, to: current, by: blocked)
        for (index, title) in trackerBlockerCategoryTitles.enumerated() {
            XCTAssertEqual(
                current.categories[index],
                previous.categories[index] + blockedByCategory[index],
                "\(title) should grow by the trackers just blocked in that category"
            )
            assertBarRedrawn(title: title, index: index, previous: previous, current: current)
        }
        XCTAssertTrue(
            blockedByCategory.indices.contains { blockedByCategory[$0] == 0 && previous.categories[$0] > 0 },
            "No category with a bar kept its value, so no bar could be checked to get shorter"
        )
    }

    private func assertPanelTotalsGrew(
        from previous: TrackerBlockerValues,
        to current: TrackerBlockerValues,
        by blocked: Int
    ) {
        XCTAssertEqual(
            current.weekly,
            previous.weekly + blocked,
            "The weekly count should grow by the trackers just blocked"
        )
        XCTAssertEqual(
            current.lifetime,
            previous.lifetime + blocked,
            "The lifetime total should grow by the trackers just blocked"
        )
    }

    /// A bar covers the category's share of the weekly total, so it must grow or shrink as that share does.
    private func assertBarRedrawn(
        title: String,
        index: Int,
        previous: TrackerBlockerValues,
        current: TrackerBlockerValues
    ) {
        let previousShare = Double(previous.categories[index]) / Double(max(previous.weekly, 1))
        let currentShare = Double(current.categories[index]) / Double(max(current.weekly, 1))
        guard currentShare != previousShare else { return }
        guard let previousFill = previous.barFills[index], let currentFill = current.barFills[index] else {
            XCTFail("The \(title) row isn't fully on screen, so its bar can't be measured")
            return
        }
        if currentShare < previousShare {
            XCTAssertLessThan(currentFill, previousFill, "The \(title) bar should be shorter against the new weekly total")
        } else if currentShare > previousShare {
            XCTAssertGreaterThan(currentFill, previousFill, "The \(title) bar should be longer against the new weekly total")
        }
    }

    /// The row icon is hidden from accessibility. It matches `TrackerCategoryRowView.UX`: a square inset from the
    /// leading edge, centred on the title, which is centred in the row while it has a single line.
    private enum CategoryRowIcon {
        static let inset: CGFloat = 12
        static let size: CGFloat = 24
    }

    /// A row partly below the sheet's edge would read as having no bar or icon.
    private func isFullyOnScreen(_ row: XCUIElement) -> Bool {
        app.windows.firstMatch.frame.contains(row.frame)
    }

    private var categoryRows: [XCUIElement] {
        trackerBlockerCategoryTitles.indices.map { sel.trackerBlockerSheetCategoryRow($0).element(in: app) }
    }

    private var trackerBlockerCategoryTitles: [String] {
        [
            .PrivacyDashboard.CrossSiteTrackers,
            .PrivacyDashboard.Fingerprinters,
            .PrivacyDashboard.TrackingContent,
            .PrivacyDashboard.SocialTrackers
        ]
    }

    func closeTrackerBlockerSheet() {
        let closeButton = sel.TRACKER_BLOCKER_SHEET_CLOSE_BUTTON.element(in: app)
        closeButton.waitAndTap()
        BaseTestCase().mozWaitForElementToNotExist(closeButton)
    }

    private func number(in element: XCUIElement, after prefix: String, timeout: TimeInterval) -> Int {
        BaseTestCase().mozWaitForElementToExist(element, timeout: timeout)
        guard let number = element.wholeNumberInLabel(after: prefix, timeout: timeout) else {
            XCTFail("No count after '\(prefix)' in '\(element.label)' (\(element.identifier))")
            return 0
        }
        return number
    }

    func assertTrackerBlockerPillIsBetweenShortcutsAndJumpBackIn() {
        let topSites = topSitesSel.TOP_SITE_ITEM_CELL.query(in: app)
        let jumpBackInTitle = jumpBackInSel.SECTION_TITLE.element(in: app)
        BaseTestCase().waitForElementsToExist([topSites.firstMatch, trackerBlockerPill, jumpBackInTitle])
        let lastTopSite = topSites.element(boundBy: topSites.count - 1)
        XCTAssertTrue(trackerBlockerPill.isBelow(element: lastTopSite), "The pill should be below the Shortcuts grid")
        XCTAssertTrue(trackerBlockerPill.isAbove(element: jumpBackInTitle), "The pill should be above Jump Back In")
    }

    func tapTrackerBlockerPill() {
        trackerBlockerPill.waitAndTap()
    }

    /// Asserts the weekly total and exactly the four category rows are shown.
    func assertTrackerBlockerWeeklySheet() {
        BaseTestCase().waitForElementsToExist([sel.TRACKER_BLOCKER_SHEET_WEEKLY_COUNT.element(in: app)] + categoryRows)
        assertNoCategoryRowAfterLast()
    }

    private func assertNoCategoryRowAfterLast() {
        let rowAfterLast = sel.trackerBlockerSheetCategoryRow(trackerBlockerCategoryTitles.count).element(in: app)
        BaseTestCase().mozWaitForElementToNotExist(rowAfterLast)
    }

    func assertTrackerBlockerPillShowsNoTrackersBlocked(timeout: TimeInterval = TIMEOUT) {
        let expected = String.FirefoxHomepage.TrackerBlocker.NoTrackersBlocked
        BaseTestCase().mozWaitForElementToExist(trackerBlockerPill, timeout: timeout)
        XCTAssertTrue(
            trackerBlockerPill.waitFor(NSPredicate(format: "label == %@", expected), timeout: timeout),
            "The pill should read '\(expected)', not '\(trackerBlockerPill.label)'"
        )
    }

    /// Asserts the first-time state of the weekly panel: the shield, the empty copy in place of the weekly count,
    /// exactly the four category rows with their icons but no bar or count, and no lifetime chip.
    func assertTrackerBlockerEmptySheet() {
        let shield = sel.TRACKER_BLOCKER_SHEET_SHIELD.element(in: app)
        let header = sel.TRACKER_BLOCKER_SHEET_HEADER.element(in: app)
        let rows = categoryRows
        BaseTestCase().waitForElementsToExist([shield, header] + rows)
        app.assertImageRendered(in: shield.frame, name: "Shield illustration")
        let emptyMessage = String(format: .PrivacyDashboard.HeaderLabelForNoTrackersBlocked, AppName.shortName.rawValue)
        XCTAssertEqual(header.label, emptyMessage, "The header should show the empty state copy")
        BaseTestCase().mozWaitForElementToNotExist(sel.TRACKER_BLOCKER_SHEET_WEEKLY_COUNT.element(in: app))

        assertNoCategoryRowAfterLast()
        for (row, title) in zip(rows, trackerBlockerCategoryTitles) {
            // A row with a count is read as "<title>: <count>", so the title alone means no count is shown
            XCTAssertEqual(row.label, title, "The \(title) row should show its title with no count")
            guard isFullyOnScreen(row) else {
                XCTFail("The \(title) row isn't fully on screen, so its icon and bar can't be checked")
                continue
            }
            XCTAssertLessThan(row.saturatedPixelRatio(), 0.01, "The \(title) row should have no bar")
            let iconArea = CGRect(
                x: row.frame.minX + CategoryRowIcon.inset,
                y: row.frame.midY - CategoryRowIcon.size / 2,
                width: CategoryRowIcon.size,
                height: CategoryRowIcon.size
            )
            app.assertImageRendered(in: iconArea, name: "\(title) icon")
        }
        // The empty footer stays in the layout with no text or background, so it can be found but shows nothing
        let footer = sel.TRACKER_BLOCKER_SHEET_TOTAL.element(in: app)
        BaseTestCase().mozWaitForElementToExist(footer)
        XCTAssertEqual(footer.label, "", "No lifetime chip should be shown")
    }
}
