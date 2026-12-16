// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class MainMenuScreen {
    private let app: XCUIApplication
    private let sel: MainMenuSelectorSet

    init(app: XCUIApplication, selectors: MainMenuSelectorSet = MainMenuSelectors()) {
        self.app = app
        self.sel = selectors
    }

    func assertDesktopSiteExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.DESKTOP_SITE.element(in: app), timeout: timeout)
    }

    func waitForMenuOptionsToExist() {
        let elements = [
            sel.BOOKMARKS_BUTTON.element(in: app),
            sel.HISTORY_BUTTON.element(in: app),
            sel.DOWNLOADS_BUTTON.element(in: app),
            sel.PASSWORDS_BUTTON.element(in: app),
            sel.SETTINGS_CELL.element(in: app)
        ]
        BaseTestCase().waitForElementsToExist(elements)
    }

	func assertMenuOptionsExist() {
		let elements = [
			sel.SETTINGS_CELL.element(in: app),
			sel.BOOKMARKS_BUTTON.element(in: app),
			sel.HISTORY_BUTTON.element(in: app),
			sel.DOWNLOADS_BUTTON.element(in: app),
			sel.PASSWORDS_BUTTON.element(in: app),
			sel.SIGN_IN_CELL.element(in: app)
		]
		BaseTestCase().waitForElementsToExist(elements)
	}

    // issue 28625: iOS 15 may not open the menu fully.
    func expandMenuOnIOS15IfNeeded() {
        if #unavailable(iOS 16) {
            app.swipeUp()
        }
    }

    /// Taps outside the menu. Needed on the homepage, whose menu has no header and so no close button.
    func dismissMenu() {
        sel.DISMISS_REGION.element(in: app).waitAndTap()
        assertMenuIsDismissed()
    }

    /// Prefer this over dismissMenu() on websites: below iOS 26 the dismiss region's center sits over
    /// the taller website menu.
    func closeMenu() {
        sel.CLOSE_BUTTON.element(in: app).waitAndTap()
        assertMenuIsDismissed()
    }

	func assertMenuIsDismissed(timeout: TimeInterval = TIMEOUT) {
		let settings = sel.SETTINGS_CELL.element(in: app)
		BaseTestCase().mozWaitForElementToNotExist(settings, timeout: timeout)
	}

    func assertMainMenuSettingsExist() {
        let settings = sel.SETTINGS_CELL.element(in: app)
        BaseTestCase().mozWaitForElementToExist(settings)
    }

    /// The badge icon is a green checkmark when Block Ads is on, a yellow to orange cross when off.
    /// Green and yellow pixels are compared since the background can be saturated (purple in private mode).
    func assertAdBlockerBadgeIsOn(timeout: TimeInterval = TIMEOUT) {
        assertAdBlockerBadge(isOn: true, timeout: timeout)
    }

    func assertAdBlockerBadgeIsOff(timeout: TimeInterval = TIMEOUT) {
        assertAdBlockerBadge(isOn: false, timeout: timeout)
    }

    private func assertAdBlockerBadge(isOn: Bool, timeout: TimeInterval) {
        let badge = sel.AD_BLOCKER_BADGE.element(in: app)
        BaseTestCase().mozWaitForElementToExist(badge, timeout: timeout)
        let greenHues = 100.0...200.0
        let yellowHues = 15.0...70.0
        let minimumIconShare = 0.005
        let predicate = NSPredicate { _, _ in
            let green = badge.shareOfPixels(inHueRange: greenHues)
            let yellow = badge.shareOfPixels(inHueRange: yellowHues)
            let (expected, other) = isOn ? (green, yellow) : (yellow, green)
            return expected > minimumIconShare && expected > other
        }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: nil)
        guard XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed else {
            let green = String(format: "%.3f", badge.shareOfPixels(inHueRange: greenHues))
            let yellow = String(format: "%.3f", badge.shareOfPixels(inHueRange: yellowHues))
            let state = isOn ? "green (ON)" : "yellow (OFF)"
            XCTFail("Expected the Ad Blocker badge icon to be \(state), green share \(green), yellow share \(yellow)")
            return
        }
    }

    func tapSettings() {
        let settings = sel.SETTINGS_CELL.element(in: app)
        BaseTestCase().mozWaitForElementToExist(settings)
        settings.waitAndTap()
    }

    func tapBookmarks() {
        let bookmarks = sel.BOOKMARKS_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(bookmarks)
        bookmarks.waitAndTap()
    }

    /// Taps "More" to show the expanded options; iOS 16 reopens the menu already expanded.
    func expandMenuIfNeeded() {
        expandTabMenuIfNeeded(in: app)
    }

    func tapPageZoom() {
        sel.PAGE_ZOOM.element(in: app).waitAndTap()
    }

    func tapPrint() {
        let print = sel.PRINT.element(in: app)
        print.mozWaitForElementToExist()
        print.waitForFrameToSettle()
        print.waitAndTap()
    }

    func tapFindInPage() {
        sel.FIND_IN_PAGE.element(in: app).waitAndTap()
    }

    func tapAddToShortcuts() {
        sel.ADD_TO_SHORTCUTS.element(in: app).waitAndTap()
    }

    func assertRemoveFromShortcutsExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.REMOVE_FROM_SHORTCUTS.element(in: app), timeout: timeout)
    }

    func tapRemoveFromShortcuts() {
        sel.REMOVE_FROM_SHORTCUTS.element(in: app).waitAndTap()
    }

    func tapBookmarkPage() {
        let bookmarkPage = sel.BOOKMARK_PAGE.element(in: app)
        BaseTestCase().mozWaitForElementToExist(bookmarkPage)
        bookmarkPage.waitAndTap()
    }

    func tapSiteProtections() {
        sel.SITE_PROTECTIONS.element(in: app).waitAndTap()
    }

    func tapHistory() {
        let history = sel.HISTORY_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(history)
        history.waitAndTap()
    }

    func tapPasswords() {
        sel.PASSWORDS_BUTTON.element(in: app).waitAndTap()
    }

    func tapReportBrokenSite() {
        expandTabMenuIfNeeded(in: app)
        sel.REPORT_BROKEN_SITE.element(in: app).waitAndTap()
    }

    func assertReaderViewIsBelowPageZoom() {
        assertMenuItem(sel.READER_VIEW, isBelow: sel.PAGE_ZOOM)
    }

    func assertSummarizePageIsBelowFindInPage(timeout: TimeInterval = TIMEOUT) {
        assertMenuItem(sel.SUMMARIZE_PAGE, isBelow: sel.FIND_IN_PAGE, timeout: timeout)
    }

    private func assertMenuItem(_ item: Selector, isBelow reference: Selector, timeout: TimeInterval = TIMEOUT) {
        let itemElement = item.element(in: app)
        let referenceElement = reference.element(in: app)
        BaseTestCase().waitForElementsToExist([referenceElement, itemElement], timeout: timeout)
        XCTAssertGreaterThanOrEqual(
            itemElement.frame.minY,
            referenceElement.frame.maxY,
            "\(item.description) should be displayed below \(reference.description)"
        )
    }

    func assertReaderViewIs(on isOn: Bool, timeout: TimeInterval = TIMEOUT) {
        assertStatus(of: sel.READER_VIEW, isOn: isOn, timeout: timeout)
    }

    func assertWebsiteDarkModeIs(on isOn: Bool, timeout: TimeInterval = TIMEOUT) {
        assertStatus(of: sel.WEBSITE_DARK_MODE, isOn: isOn, timeout: timeout)
    }

    func tapWebsiteDarkMode() {
        sel.WEBSITE_DARK_MODE.element(in: app).waitAndTap()
    }

    func assertDesktopSiteIs(on isOn: Bool, timeout: TimeInterval = TIMEOUT) {
        assertStatus(of: sel.DESKTOP_SITE, isOn: isOn, timeout: timeout)
    }

    private func assertStatus(of item: Selector, isOn: Bool, timeout: TimeInterval) {
        let cell = item.element(in: app)
        let status = isOn ? sel.MENU_ITEM_STATUS_ON : sel.MENU_ITEM_STATUS_OFF
        BaseTestCase().mozWaitForElementToExist(cell, timeout: timeout)
        BaseTestCase().mozWaitForElementToExist(cell.staticTexts[status.value], timeout: timeout)
    }

    func tapDesktopSite() {
        sel.DESKTOP_SITE.element(in: app).waitAndTap()
    }

    func tapReaderView() {
        sel.READER_VIEW.element(in: app).waitAndTap()
    }

    func assertTranslatePageItemDoesNotExist() {
        assertMenuItemDoesNotExist(AccessibilityIdentifiers.MainMenu.translatePage)
    }

    func assertSummarizePageItemDoesNotExist() {
        assertMenuItemDoesNotExist(AccessibilityIdentifiers.MainMenu.summarizePage)
    }

    private func assertMenuItemDoesNotExist(_ identifier: String) {
        // Wait for a stable Main Menu element to render first, otherwise the absence
        // check can pass simply because the menu hasn't finished loading yet.
        BaseTestCase().mozWaitForElementToExist(sel.SETTINGS_CELL.element(in: app))
        let item = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        BaseTestCase().mozWaitForElementToNotExist(item)
    }
}
