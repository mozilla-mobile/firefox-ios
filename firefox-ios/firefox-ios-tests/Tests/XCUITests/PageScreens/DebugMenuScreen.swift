// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class DebugMenuScreen {
    private let app: XCUIApplication
    private let selectors = DebugMenuSelectors()

    init(app: XCUIApplication) {
        self.app = app
    }

    func assertMenuIsAboveRateOnAppStore() {
        let menuRow = selectors.menuRow.element(in: app)
        let rateOnAppStoreRow = selectors.rateOnAppStoreRow.element(in: app)
        BaseTestCase().waitForElementsToExist([menuRow, rateOnAppStoreRow])
        XCTAssertTrue(menuRow.isAbove(element: rateOnAppStoreRow))
    }

    func assertMenuRowShown() {
        BaseTestCase().mozWaitForElementToExist(selectors.menuRow.element(in: app))
    }

    func typeSearch(_ query: String) {
        let searchField = selectors.searchField.element(in: app)
        searchField.waitAndTap()
        searchField.typeText(query)
    }

    func assertRemoteSettingsSearchResults() {
        BaseTestCase().mozWaitForElementToExist(selectors.remoteSettingsServerRow.element(in: app))
        BaseTestCase().mozWaitForElementToNotExist(selectors.experimentsRow.element(in: app))
    }

    func openRemoteSettingsServerAndSelectProduction() {
        selectors.remoteSettingsServerRow.element(in: app).waitAndTap()
        BaseTestCase().mozWaitForElementToExist(selectors.remoteSettingsServerAlert.element(in: app))
        selectors.productionButton.element(in: app).waitAndTap()
    }

    func assertNoResults() {
        BaseTestCase().mozWaitForElementToExist(selectors.emptyState.element(in: app))
    }

    func clearSearch() {
        selectors.clearSearchButton.element(in: app).waitAndTap()
    }

    func assertExperimentsResultShown() {
        BaseTestCase().mozWaitForElementToExist(selectors.experimentsRow.element(in: app))
    }

    func assertExperimentsScreenShown() {
        BaseTestCase().mozWaitForElementToExist(selectors.experimentsNavigationBar.element(in: app))
    }
}
