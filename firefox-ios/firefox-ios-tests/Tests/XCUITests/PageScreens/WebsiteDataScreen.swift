// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class WebsiteDataScreen {
    private let app: XCUIApplication
    private let sel: WebsiteDataSelectorsSet

    init(app: XCUIApplication, selectors: WebsiteDataSelectorsSet = WebsiteDataSelectors()) {
        self.app = app
        self.sel = selectors
    }

    /// Clears all website data, checks the list is empty and returns to the browser.
    func clearAllWebsiteData() {
        tapClearAllAndConfirm()
        assertAllWebsiteDataCleared()
        navigateBackToBrowser()
    }

    func tapClearAllAndConfirm() {
        BaseTestCase().mozWaitForElementToExist(sel.TABLE_WEBSITE_DATA.element(in: app))
        waitForLoadingToFinish()
        sel.clearAllLabel(in: app).waitAndTap()
        confirmClearAlert()
    }

    /// Selects the row of `host` and clears only that entry.
    func clearWebsiteData(host: String) {
        sel.websiteDataRow(host: host).element(in: app).waitAndTap()
        sel.CLEAR_ONE_ITEM_LABEL.element(in: app).waitAndTap()
        confirmClearAlert()
    }

    private func confirmClearAlert() {
        let okButton = sel.ALERT_OK_BUTTON.element(in: app)
        okButton.waitAndTap()
        BaseTestCase().mozWaitForElementToNotExist(okButton)
    }

    func filterSites(by text: String) {
        // On iOS 26 and later the search field can be scrolled out of view
        sel.TABLE_WEBSITE_DATA.element(in: app).swipeDown()
        let didType = sel.FILTER_SITES_FIELD.element(in: app).tapAndTypeTextWhenFocused(text)
        XCTAssertTrue(didType, "The Filter Sites field never got keyboard focus")
    }

    func cancelFilter() {
        sel.cancelFilterButton(isIPad: BaseTestCase().iPad()).element(in: app).waitAndTap()
        BaseTestCase().mozWaitForElementToNotExist(sel.FILTER_RESULTS_TABLE.element(in: app))
    }

    func assertOnlyFilterResult(host: String) {
        BaseTestCase().mozWaitForElementToExist(sel.filterResultRow(host: host).element(in: app))
        let secondResult = sel.FILTER_RESULT_SITE_CELLS.query(in: app).element(boundBy: 1)
        BaseTestCase().mozWaitForElementToNotExist(secondResult)
    }

    func assertAllWebsiteDataCleared() {
        // The table clears asynchronously; wait for the rows to be removed before asserting the count.
        let rowImages = sel.websiteDataRowImages(app)
        BaseTestCase().mozWaitForElementToNotExist(rowImages.firstMatch)
        XCTAssertEqual(rowImages.count, 0, "The Website data has not cleared correctly")
    }

    func navigateBackToBrowser() {
        let isIPhoneDuo = BaseTestCase().iPhoneDuo()
        let backToDataManagement = isIPhoneDuo ? sel.BUTTON_BACK : sel.BUTTON_DATA_MANAGEMENT
        let backToSettings = isIPhoneDuo ? sel.BUTTON_BACK : sel.BUTTON_SETTINGS

        // Add wait for back button to be enabled
        let backButton = backToDataManagement.element(in: app)
        BaseTestCase().mozWaitElementEnabled(element: backButton, timeout: TIMEOUT)
        backButton.waitAndTap()
        if isIPhoneDuo {
            // Both screens use the same back button identifier, so make sure the first tap has landed
            BaseTestCase().mozWaitForElementToExist(sel.NAVBAR_DATA_MANAGEMENT.element(in: app))
        }
        backToSettings.element(in: app).waitAndTap()
        sel.BUTTON_DONE.element(in: app).waitAndTap()
    }

    /// The first load after a fresh install can take over 10 seconds on iOS 27.
    private func waitForLoadingToFinish() {
        BaseTestCase().mozWaitForElementToNotExist(app.activityIndicators.firstMatch, timeout: TIMEOUT_LONG)
    }

    func waitUntilListIsReady(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.TABLE_WEBSITE_DATA.element(in: app), timeout: timeout)
        waitForLoadingToFinish()

        let circleInCells = sel.circleImageInsideCells(app)
        BaseTestCase().mozWaitForElementToExist(circleInCells, timeout: timeout)
    }

    func expandShowMoreIfNeeded() {
        let showMore = sel.CELL_SHOW_MORE.element(in: app)
        if showMore.exists {
            showMore.waitAndTap()
        }
    }

    func assertWebsiteDataRowExists(host: String, timeout: TimeInterval = TIMEOUT) {
        waitUntilListIsReady(timeout: timeout)
        expandShowMoreIfNeeded()
        BaseTestCase().mozWaitForElementToExist(sel.websiteDataRow(host: host).element(in: app), timeout: timeout)
    }

    func assertWebsiteDataRowDoesNotExist(host: String) {
        BaseTestCase().mozWaitForElementToNotExist(sel.websiteDataRow(host: host).element(in: app))
    }
}
