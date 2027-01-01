// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

/// Rows on Settings → Search that have no switch.
enum SearchSettingsSwitchlessRow: String {
    case defaultEngine
    case addEngine
    case suggestLearnMore
}

@MainActor
final class SearchSettingsScreen {
    private let app: XCUIApplication
    private let sel: SearchSettingsSelectorsSet

    private var navBar: XCUIElement { sel.NAVBAR.element(in: app) }
    private var trendingSearchesToggle: XCUIElement { sel.TRENDING_SEARCH_SWITCH.element(in: app) }
    private var recentSearchesToggle: XCUIElement { sel.RECENT_SEARCH_SWITCH.element(in: app) }
    private var defaultSearchEngineSectionTitle: XCUIElement { sel.DEFAULT_SEARCH_ENGINE_SECTION_TITLE.element(in: app) }
    private var defaultSearchEngineRow: XCUIElement { sel.DEFAULT_SEARCH_ENGINE_ROW.element(in: app) }
    private var googleLensRow: XCUIElement { sel.GOOGLE_LENS_ROW.element(in: app) }
    private var googleLensToggle: XCUIElement { googleLensRow.switches.firstMatch }
    private var alternativeSearchEnginesSectionTitle: XCUIElement {
        sel.ALTERNATIVE_SEARCH_ENGINES_SECTION_TITLE.element(in: app)
    }

    init(app: XCUIApplication, selectors: SearchSettingsSelectorsSet = SearchSettingsSelectors()) {
        self.app = app
        self.sel = selectors
    }

    func assertNavBarVisible() {
        BaseTestCase().mozWaitForElementToExist(navBar)
    }

    func tapOnBackButton() {
        var backButton = sel.BACK_BUTTON.element(in: app)
        if #available(iOS 26, *) {
            backButton = sel.BACK_BUTTON_iOS26.element(in: app)
        }
        backButton.waitAndTap()
    }

    func assertTrendingSearchesSwitchIsOn() {
        BaseTestCase().mozWaitForElementToExist(trendingSearchesToggle)

        let value = trendingSearchesToggle.value as? String
        XCTAssertEqual(value, "1", "Expected 'Enable Trending Searches' switch to be ON (value = 1), but got \(String(describing: value))")
    }

    func tapOnTrendingSearchesSwitch() {
        trendingSearchesToggle.waitAndTap()
    }

    func assertTrendingSearchesSwitchIsOff() {
        BaseTestCase().mozWaitForElementToExist(trendingSearchesToggle)

        let value = trendingSearchesToggle.value as? String
        XCTAssertEqual(value, "0", "Expected 'Enable Translations' switch to be OFF (value = 0), but got \(String(describing: value))")
    }

    func assertTrendingSearchesSwitchDoesNotExist() {
        BaseTestCase().mozWaitForElementToNotExist(trendingSearchesToggle)
    }

    func assertRecentSearchesSwitchIsOn() {
        BaseTestCase().mozWaitForElementToExist(recentSearchesToggle)

        let value = recentSearchesToggle.value as? String
        XCTAssertEqual(value, "1", "Expected 'Enable Recent Searches' switch to be ON (value = 1), but got \(String(describing: value))")
    }

    func tapOnRecentSearchesSwitch() {
        recentSearchesToggle.waitAndTap()
    }

    func assertRecentSearchesSwitchIsOff() {
        BaseTestCase().mozWaitForElementToExist(recentSearchesToggle)

        let value = recentSearchesToggle.value as? String
        XCTAssertEqual(value, "0", "Expected 'Enable Recent Searches' switch to be OFF (value = 0), but got \(String(describing: value))")
    }

    func assertRecentSearchesSwitchDoesNotExist() {
        BaseTestCase().mozWaitForElementToNotExist(recentSearchesToggle)
    }

    func waitForSearchEngineSelectionComplete(timeout: TimeInterval = TIMEOUT) {
        let defaultSearchEngineNavBar = sel.DEFAULT_SEARCH_ENGINE_NAVBAR.element(in: app)
        BaseTestCase().mozWaitForElementToNotExist(defaultSearchEngineNavBar, timeout: timeout)
    }

    /// Opens the default engine picker from Settings → Search and picks `engineName`.
    func selectDefaultSearchEngine(named engineName: String) {
        defaultSearchEngineRow.waitAndTap()
        sel.searchEngineRow(named: engineName).element(in: app).waitAndTap()
        waitForSearchEngineSelectionComplete()
    }

    func assertDefaultSearchEngine(is engineName: String) {
        BaseTestCase().mozWaitForElementToExist(defaultSearchEngineRow)
        BaseTestCase().mozWaitForValueContains(defaultSearchEngineRow, value: engineName)
    }

    func assertAlternativeSearchEngineIsEnabled(named engineName: String) {
        let engineRow = sel.alternativeSearchEngineRow(named: engineName).element(in: app)
        assertSwitch(engineRow.switches.firstMatch, named: "\(engineName) alternative engine", isOn: true)
    }

    func assertGoogleLensToggleExists() {
        BaseTestCase().mozWaitForElementToExist(googleLensRow)
    }

    func assertGoogleLensToggleDoesNotExist() {
        BaseTestCase().mozWaitForElementToNotExist(googleLensRow)
    }

    /// The row's label joins the title and description, and the rest of the copy is the section footnote.
    func assertGoogleLensToggleIsDisplayedWithDescription() {
        let copy = String.Settings.Search.GoogleLens.self
        let footnote = sel.GOOGLE_LENS_FOOTNOTE.element(in: app)
        BaseTestCase().waitForElementsToExist([googleLensRow, googleLensToggle, footnote])
        XCTAssertTrue(googleLensRow.isHittable, "Expected the Google Lens toggle to be on screen")
        XCTAssertEqual(googleLensRow.label, "\(copy.Title), \(copy.Description)")
    }

    func tapOnGoogleLensToggle() {
        googleLensToggle.waitAndTap()
    }

    func assertGoogleLensToggle(isOn: Bool) {
        assertSwitch(googleLensToggle, named: "Google Lens toggle", isOn: isOn)
    }

    func assertDefaultSearchEngineSectionExists() {
        BaseTestCase().mozWaitForElementToExist(defaultSearchEngineSectionTitle)
    }

    func assertAlternativeSearchEnginesSectionExists() {
        BaseTestCase().mozWaitForElementToExist(alternativeSearchEnginesSectionTitle)
    }

    func assertSearchEngineExists(named engineName: String) {
        BaseTestCase().mozWaitForElementToExist(sel.searchEngineRow(named: engineName).element(in: app))
    }

    func assertAddSearchEngineRowExists() {
        assertRowExists(sel.ADD_SEARCH_ENGINE_ROW)
    }

    func assertShowSearchSuggestionsSwitchIsOn() {
        assertSwitch(sel.SHOW_SEARCH_SUGGESTIONS_SWITCH, isOn: true)
    }

    func tapOnShowSearchSuggestionsSwitch() {
        tapOnSwitch(sel.SHOW_SEARCH_SUGGESTIONS_SWITCH)
    }

    func assertShowInPrivateSessionsSwitchIsOff() {
        assertSwitch(sel.SHOW_IN_PRIVATE_SESSIONS_SWITCH, isOn: false)
    }

    func assertSearchBrowsingHistorySwitchIsOn() {
        assertSwitch(sel.SEARCH_BROWSING_HISTORY_SWITCH, isOn: true)
    }

    func assertSearchBrowsingHistorySwitchIsOff() {
        assertSwitch(sel.SEARCH_BROWSING_HISTORY_SWITCH, isOn: false)
    }

    func tapOnSearchBrowsingHistorySwitch() {
        tapOnSwitch(sel.SEARCH_BROWSING_HISTORY_SWITCH)
    }

    func assertSearchBrowsingHistorySwitchIsDisplayed() {
        assertSwitchIsDisplayed(sel.SEARCH_BROWSING_HISTORY_SWITCH,
                                showing: sel.SEARCH_BROWSING_HISTORY_DISPLAYED_TEXT)
    }

    func assertSearchBookmarksSwitchIsOn() {
        assertSwitch(sel.SEARCH_BOOKMARKS_SWITCH, isOn: true)
    }

    func assertSearchSyncedTabsSwitchIsOn() {
        assertSwitch(sel.SEARCH_SYNCED_TABS_SWITCH, isOn: true)
    }

    func assertSuggestionsFromTheWebSwitchIsOn() {
        assertSwitch(sel.SUGGESTIONS_FROM_THE_WEB_SWITCH, isOn: true)
    }

    func assertSuggestionsFromTheWebSwitchIsOff() {
        assertSwitch(sel.SUGGESTIONS_FROM_THE_WEB_SWITCH, isOn: false)
    }

    func tapOnSuggestionsFromTheWebSwitch() {
        tapOnSwitch(sel.SUGGESTIONS_FROM_THE_WEB_SWITCH)
    }

    func assertSuggestionsFromTheWebSwitchIsDisplayed() {
        assertSwitchIsDisplayed(sel.SUGGESTIONS_FROM_THE_WEB_SWITCH,
                                showing: sel.SUGGESTIONS_FROM_THE_WEB_DISPLAYED_TEXT)
    }

    func assertSuggestionsFromSponsorsSwitchIsOn() {
        assertSwitch(sel.SUGGESTIONS_FROM_SPONSORS_SWITCH, isOn: true)
    }

    func assertSuggestionsFromSponsorsSwitchIsOff() {
        assertSwitch(sel.SUGGESTIONS_FROM_SPONSORS_SWITCH, isOn: false)
    }

    func tapOnSuggestionsFromSponsorsSwitch() {
        tapOnSwitch(sel.SUGGESTIONS_FROM_SPONSORS_SWITCH)
    }

    func assertSuggestionsFromSponsorsSwitchIsDisplayed() {
        assertSwitchIsDisplayed(sel.SUGGESTIONS_FROM_SPONSORS_SWITCH,
                                showing: sel.SUGGESTIONS_FROM_SPONSORS_DISPLAYED_TEXT)
    }

    func assertLearnMoreAboutFirefoxSuggestRowExists() {
        assertRowExists(sel.LEARN_MORE_ABOUT_FIREFOX_SUGGEST_ROW)
    }

    func openAddSearchEngine() {
        let addRow = sel.ADD_SEARCH_ENGINE_ROW.element(in: app)
        BaseTestCase().scrollToElement(addRow, isHittable: true)
        addRow.waitAndTap()
    }

    func typeCustomEngineTitle(_ title: String) {
        let titleField = sel.CUSTOM_ENGINE_TITLE_FIELD.element(in: app)
        // iOS 27 never reports this field as hittable, so tap it without checking hittability first.
        titleField.waitAndTap()
        XCTAssertTrue(titleField.waitForKeyboardFocus(), "The custom engine title field never got focus")
        titleField.typeText(title)
    }

    func pasteCustomEngineURL(_ url: String) {
        let urlField = sel.CUSTOM_ENGINE_URL_FIELD.element(in: app)
        let pasteOption = sel.CUSTOM_ENGINE_PASTE_OPTION.element(in: app)
        // Pasted through the system edit menu, not read by the app itself (unlike the Today widget tests),
        // so iOS 27 still delivers it. The value check catches it if that ever stops working.
        UIPasteboard.general.string = url
        urlField.waitAndTap()
        urlField.pressWithRetry(duration: 1.5, element: pasteOption)
        pasteOption.waitAndTap()
        BaseTestCase().mozWaitForValueContains(urlField, value: url)
    }

    func tapSaveCustomEngine() {
        sel.CUSTOM_ENGINE_SAVE_BUTTON.element(in: app).waitAndTap()
    }

    /// Adds an engine from Settings → Search and waits to be back on the Search settings screen.
    func addCustomSearchEngine(title: String, url: String) {
        openAddSearchEngine()
        typeCustomEngineTitle(title)
        pasteCustomEngineURL(url)
        tapSaveCustomEngine()
        BaseTestCase().mozWaitForElementToNotExist(sel.CUSTOM_ENGINE_PASTE_BANNER.element(in: app))
        BaseTestCase().mozWaitForElementToNotExist(sel.CUSTOM_ENGINE_SAVE_BUTTON.element(in: app))
        assertNavBarVisible()
    }

    func tapEditButton() {
        sel.EDIT_BUTTON.element(in: app).waitAndTap()
    }

    func assertEditButton(isEnabled: Bool) {
        assertNavBarButton(sel.EDIT_BUTTON, isEnabled: isEnabled)
    }

    func assertDoneButtonIsEnabled() {
        assertNavBarButton(sel.DONE_BUTTON, isEnabled: true)
    }

    func assertDoneButtonDoesNotExist() {
        BaseTestCase().mozWaitForElementToNotExist(sel.DONE_BUTTON.element(in: app))
    }

    func assertDeleteControlExists(forEngine engineName: String) {
        BaseTestCase().mozWaitForElementToExist(sel.deleteEngineButton(named: engineName).element(in: app))
    }

    /// Opens the default engine picker and leaves it without choosing an engine.
    func openAndCancelDefaultSearchEnginePicker() {
        defaultSearchEngineRow.waitAndTap()
        sel.ENGINE_PICKER_CANCEL_BUTTON.element(in: app).waitAndTap()
        waitForSearchEngineSelectionComplete()
    }

    func assertAllRowsHaveSwitches(except switchlessRows: [SearchSettingsSwitchlessRow]) {
        let cells = sel.SETTINGS_TABLE.element(in: app).cells
        var switchCount = 0
        var cellCount = 0
        let outcome = pollUntil(timeout: TIMEOUT) {
            switchCount = cells.switches.count
            cellCount = cells.count
            return cellCount > switchlessRows.count && switchCount == cellCount - switchlessRows.count
        }
        let excluded = switchlessRows.map(\.rawValue).joined(separator: ", ")
        XCTAssertTrue(
            outcome.satisfied,
            "Expected a switch on every row except \(switchlessRows.count) (\(excluded)), "
                + "but found \(switchCount) switches in \(cellCount) rows"
        )
    }

    func deleteCustomSearchEngine(named engineName: String) {
        tapEditButton()
        sel.deleteEngineButton(named: engineName).element(in: app).waitAndTap()
        sel.DELETE_ENGINE_CONFIRM_BUTTON.element(in: app).waitAndTap()
    }

    func assertCustomEngineFormErrorAlertShown() {
        BaseTestCase().waitForElementsToExist([
            sel.CUSTOM_ENGINE_FORM_ERROR_ALERT.element(in: app),
            sel.CUSTOM_ENGINE_FORM_ERROR_MESSAGE.element(in: app)
        ])
    }

    private func assertNavBarButton(_ selector: Selector, isEnabled: Bool) {
        let button = selector.element(in: app)
        BaseTestCase().mozWaitForElementToExist(button)
        let matchesState = button.waitFor(NSPredicate(format: "enabled == %@", NSNumber(value: isEnabled)))
        XCTAssertTrue(matchesState, "Expected '\(selector.description)' to be \(isEnabled ? "enabled" : "disabled")")
    }

    /// Rows further down the search settings table are only added to the accessibility tree once the
    /// table view has scrolled them into range, hence the scroll before every assertion.
    private func assertRowExists(_ selector: Selector) {
        let element = selector.element(in: app)
        BaseTestCase().scrollToElement(element)
        BaseTestCase().mozWaitForElementToExist(element)
    }

    private func tapOnSwitch(_ selector: Selector) {
        let toggle = selector.element(in: app)
        BaseTestCase().scrollToElement(toggle, isHittable: true)
        let initialValue = toggle.value as? String
        toggle.waitAndTap()
        // A tap landing while the table still decelerates from the scroll only stops it
        if toggle.value as? String == initialValue {
            toggle.waitAndTap()
        }
    }

    /// A row's title and description are set on its switch as one accessibility label, so that is
    /// where the copy shown next to the toggle can be read back from.
    private func assertSwitchIsDisplayed(_ selector: Selector, showing expectedLabel: String) {
        let toggle = selector.element(in: app)
        BaseTestCase().scrollToElement(toggle, isHittable: true)
        BaseTestCase().mozWaitForElementToExist(toggle)

        XCTAssertTrue(toggle.isHittable, "Expected '\(selector.description)' to be on screen")
        XCTAssertEqual(
            toggle.label,
            expectedLabel,
            "'\(selector.description)' is not showing the expected title and description"
        )
    }

    private func assertSwitch(_ selector: Selector, isOn: Bool) {
        assertSwitch(selector.element(in: app), named: selector.description, isOn: isOn)
    }

    private func assertSwitch(_ element: XCUIElement, named name: String, isOn: Bool) {
        BaseTestCase().scrollToElement(element)
        BaseTestCase().mozWaitForElementToExist(element)

        let expectedValue = isOn ? "1" : "0"
        let value = element.value as? String
        XCTAssertEqual(
            value,
            expectedValue,
            "Expected '\(name)' to be \(isOn ? "ON" : "OFF"), but got \(String(describing: value))"
        )
    }
}
