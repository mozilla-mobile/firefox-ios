// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

/// The button the user can place in the middle of the navigation toolbar, from Settings → Toolbar.
enum NavigationToolbarMiddleButton {
    case home
    case newTab
}

@MainActor
final class SettingScreen {
    private let app: XCUIApplication
    private let sel: SettingsSelectorsSet

    init(app: XCUIApplication, selectors: SettingsSelectorsSet = SettingsSelectors()) {
        self.app = app
        self.sel = selectors
    }

    private var clearDataCell: XCUIElement { sel.CLEAR_PRIVATE_DATA_CELL.element(in: app) }
    private var okButton: XCUIElement { sel.ALERT_OK_BUTTON.element(in: app)}
    private var toggle: XCUIElement { sel.BLOCK_POPUPS_SWITCH.element(in: app) }
    private var copiedLinksToggle: XCUIElement {
        app.tables.cells.switches["Offer to Open Copied Links, When opening Firefox"]
    }
    private var translationCell: XCUIElement { sel.TRANSLATION_CELL_TITLE.element(in: app) }
    private var toolbarCell: XCUIElement { sel.TOOLBAR_CELL.element(in: app) }
    private var bottomToolbarButton: XCUIElement { sel.BOTTOM_TOOLBAR_BUTTON.element(in: app) }
    private var topToolbarButton: XCUIElement { sel.TOP_TOOLBAR_BUTTON.element(in: app) }
    private var summarizeCell: XCUIElement { sel.SUMMARIZE_CELL.element(in: app) }
    private var quickAnswersCell: XCUIElement { sel.QUICK_ANSWERS_CELL.element(in: app) }

    func closeSettingsWithDoneButton() {
        let doneButton = sel.DONE_BUTTON.element(in: app)
        BaseTestCase().scrollToElement(doneButton, swipe: "down")
        BaseTestCase().mozWaitElementHittable(element: doneButton, timeout: TIMEOUT)
        doneButton.waitAndTap()
    }

    /// Asserts the native settings table renders with the light app theme, judged by its average luminance.
    func assertSettingsTableIsLight(timeout: TimeInterval = TIMEOUT) {
        let table = sel.MAIN_SETTINGS_TABLE.element(in: app)
        BaseTestCase().mozWaitForElementToExist(table, timeout: timeout)
        let isLight = table.waitForLuminance(timeout: timeout) { $0 > 0.65 }
        XCTAssertTrue(isLight, "The app theme should stay light, settings luminance: \(table.averageLuminance())")
    }

    func rotateDevice(to orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
    }

    func validatePrivacyOptions(timeout: TimeInterval = TIMEOUT_LONG) {
        let settingsTable = sel.SETTINGS_TABLE.element(in: app)

        let requiredElements = [
            settingsTable.cells[sel.AUTOFILLS_PASSWORDS_CELL.value],
            settingsTable.cells[sel.CLEAR_DATA_CELL.value],
            settingsTable.switches[sel.CLOSE_PRIVATE_TABS_SWITCH.value],
            settingsTable.cells[sel.CONTENT_BLOCKER_CELL.value],
            settingsTable.cells[sel.NOTIFICATIONS_CELL.value],
            settingsTable.cells[sel.PRIVACY_POLICY_CELL.value]
        ]
        BaseTestCase().waitForElementsToExist(requiredElements, timeout: timeout)
    }

    func validateAutofillPasswordOptions() {
        let settingsTable = sel.SETTINGS_TABLE.element(in: app)

        let requiredElements = [
            settingsTable.cells[sel.LOGINS_CELL.value],
            settingsTable.cells[sel.CREDIT_CARDS_CELL.value],
            settingsTable.cells[sel.ADDRESS_CELL.value]
        ]
        BaseTestCase().waitForElementsToExist(requiredElements)
    }

    func clearPrivateDataAndConfirm() {
        clearDataCell.waitAndTap()

        BaseTestCase().mozWaitForElementToExist(okButton)
        okButton.waitAndTap()
    }

    /// From the Settings root, opens Data Management and then Website Data.
    func openWebsiteData() {
        let settingsTable = sel.SETTINGS_TABLE.element(in: app)
        let dataManagementCell = settingsTable.cells[sel.CLEAR_DATA_CELL.value]
        BaseTestCase().scrollToElement(dataManagementCell, swipeableElement: settingsTable)
        dataManagementCell.waitAndTap()
        sel.WEBSITE_DATA_CELL.element(in: app).waitAndTap()
    }

    func tryTapClearPrivateDataButton() {
        clearDataCell.waitAndTap()
    }

    func assertConfirmationAlertNotPresent() {
        BaseTestCase().mozWaitForElementToNotExist(okButton)
    }

    func waitForClearPrivateDataCellSync() {
        BaseTestCase().mozWaitForElementToExist(clearDataCell)
    }

    func swipeUpFromNewTabCell() {
        let newTab = sel.NEW_TAB_CELL.element(in: app)
        BaseTestCase().mozWaitForElementToExist(newTab)
        newTab.swipeUp()
    }

    func waitForSettingsRoot(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.SETTINGS_TITLE.element(in: app), timeout: timeout)
    }

    /// Waits on the theme buttons rather than the "Appearance" title: Appearance opened through
    /// a deeplink has no navigation title.
    func waitForThemeOptions(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.DARK_THEME_BUTTON.element(in: app), timeout: timeout)
    }

    func waitForBrowsingLinksSection() {
        let browsingSection = sel.BROWSING_LINKS_SECTION.element(in: app)
        BaseTestCase().mozWaitForElementToExist(browsingSection)
    }

    func assertBlockPopUpsSwitchIsOn() {
        BaseTestCase().mozWaitForElementToExist(toggle)

        let value = toggle.value as? String
        XCTAssertEqual(value, "1", "Expected 'Block Pop-Ups' switch to be ON (value = 1), but got \(String(describing: value))")
    }

    /// Checks the Send Technical Data and Send Crash Reports switches, near the bottom of Settings, are on.
    func assertDataCollectionSwitchesAreOn() {
        for (selector, name) in [(sel.SEND_TECHNICAL_DATA_SWITCH, "Send Technical Data"),
                                 (sel.SEND_CRASH_REPORTS_SWITCH, "Send Crash Reports")] {
            let toggle = selector.element(in: app)
            BaseTestCase().scrollToElement(toggle)
            BaseTestCase().mozWaitForElementToExist(toggle)
            XCTAssertEqual(toggle.value as? String, "1", "Expected the '\(name)' switch to be ON")
        }
    }

    func tapOnBlockPopupsSwitch() {
        toggle.waitAndTap()
    }

    func assertBlockPopUpsSwitchIsOff() {
        let toggle = sel.BLOCK_POPUPS_SWITCH.element(in: app)
        BaseTestCase().mozWaitForElementToExist(toggle)

        let value = toggle.value as? String
        XCTAssertEqual(value, "0", "Expected 'Block Pop-Ups' switch to be OFF (value = 0), but got \(String(describing: value))")
    }

    func assertCopiedLinksToggleIsOff() {
        BaseTestCase().mozWaitForElementToExist(copiedLinksToggle)

        let value = copiedLinksToggle.value as? String
        XCTAssertEqual(
            value,
            "0",
            "Expected 'Offer to Open Copied Links, When opening Firefox' switch to be OFF (value = 0), but got \(String(describing: value))"
        )
    }

    func assertCopiedLinksToggleIsOn() {
        BaseTestCase().mozWaitForElementToExist(copiedLinksToggle)

        let value = copiedLinksToggle.value as? String
        XCTAssertEqual(
            value,
            "1",
            "Expected 'Offer to Open Copied Links, When opening Firefox' switch to be ON (value = 1), but got \(String(describing: value))"
        )
    }

    func tapCopiedLinksToggle() {
        BaseTestCase().mozWaitForElementToExist(copiedLinksToggle)
        copiedLinksToggle.waitAndTap()
    }

    func navigateBackToHomePage() {
        sel.TITLE.element(in: app).waitAndTap()
        sel.NAVIGATIONBAR.element(in: app).waitAndTap()
    }

    func connectSettingSwipeUp() {
        let connectSetting = sel.CONNECT_SETTING.element(in: app)
        BaseTestCase().mozWaitForElementToExist(connectSetting)
        connectSetting.swipeUp()
    }

    func assertSettingsScreenExists() {
        let table = app.tables.element(boundBy: 0)
        BaseTestCase().mozWaitForElementToExist(table)
    }

    func assertSettingsScreenDismissed(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToNotExist(sel.MAIN_SETTINGS_TABLE.element(in: app), timeout: timeout)
    }

    func assertLayout() {
        let title = sel.SETTINGS_TITLE.element(in: app)
        let done = sel.DONE_BUTTON.element(in: app)
        let defaultBrowser = sel.DEFAULT_BROWSER_CELL.element(in: app)

        BaseTestCase().mozWaitForElementToExist(title)
        XCTAssertTrue(title.isLeftOf(rightElement: done))
        XCTAssertTrue(done.isAbove(element: defaultBrowser))
        XCTAssertTrue(title.isAbove(element: defaultBrowser))
    }

    func assertAllRowsVisible() {
        let table = app.tables.element(boundBy: 0)
        BaseTestCase().mozWaitForElementToExist(table)

        // Toolbar check only on iPhone
        if !BaseTestCase().iPad() {
            let toolbar = sel.TOOLBAR_CELL.element(in: app)
            let doneButton = sel.DONE_BUTTON.element(in: app)
            BaseTestCase().mozWaitForElementToExist(toolbar)
            BaseTestCase().scrollToElement(toolbar)
            XCTAssertTrue(toolbar.isVisible())

            // Ensure we start from the very top
            BaseTestCase().scrollToElement(doneButton, swipe: "down")
        }

        // Iterate over all expected cells
        for selector in sel.ALL_CELLS() {
            let element = selector.element(in: app)
            BaseTestCase().scrollToElement(element)
            BaseTestCase().mozWaitForElementToExist(element)
            XCTAssertTrue(element.isVisible(), "\(selector.description) is not visible")
        }
    }

    func openBrowsingSettings() {
        let cell = sel.BROWSING_CELL_TITLE.element(in: app)
        BaseTestCase().mozWaitForElementToExist(cell)
        cell.waitAndTap()
    }

    func openHomepageSettings() {
        sel.HOMEPAGE_CELL.element(in: app).waitAndTap()
    }

    func openNotificationsSettings() {
        sel.NOTIFICATIONS_CELL.element(in: app).waitAndTap()
    }

    func navigateToToolbarSettings() {
        BaseTestCase().mozWaitForElementToExist(toolbarCell)
        toolbarCell.waitAndTap()
    }

    func selectBottomToolbar() {
        BaseTestCase().mozWaitForElementToExist(bottomToolbarButton)
        bottomToolbarButton.waitAndTap()
    }

    func selectTopToolbar() {
        BaseTestCase().mozWaitForElementToExist(topToolbarButton)
        topToolbarButton.waitAndTap()
    }

    /// From the Settings root, places the address bar at the top or the bottom, then closes Settings.
    func setAddressBarPosition(atTop: Bool) {
        navigateToToolbarSettings()
        if atTop {
            selectTopToolbar()
        } else {
            selectBottomToolbar()
        }
        tapBackToSettings()
        closeSettingsWithDoneButton()
    }

    /// Picks which button sits in the middle of the navigation toolbar. The Home option is what makes
    /// the custom homepage URL reachable, as the default New Tab button ignores it.
    func selectNavigationToolbarMiddleButton(_ button: NavigationToolbarMiddleButton) {
        let option = switch button {
        case .home: sel.NAVIGATION_TOOLBAR_HOME_BUTTON.element(in: app)
        case .newTab: sel.NAVIGATION_TOOLBAR_NEW_TAB_BUTTON.element(in: app)
        }
        BaseTestCase().mozWaitForElementToExist(option)
        option.waitAndTap()
        BaseTestCase().mozWaitForValueContains(option, value: "1")
    }

    func navigateToDisplaySettings() {
        let cell = sel.DISPLAY_THEME_CELL.element(in: app)
        BaseTestCase().mozWaitForElementToExist(cell)
        cell.waitAndTap()
    }

    func assertAppearanceScreenIsShown() {
        let navBar = sel.APPEARANCE_NAVIGATION_BAR.element(in: app)
        BaseTestCase().mozWaitForElementToExist(navBar)
    }

    func assertDarkModeToggleExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.DARK_MODE_TOGGLE.element(in: app), timeout: timeout)
    }

    func assertAutomaticThemeSelected(_ selected: Bool = true) {
        let button = sel.AUTOMATIC_THEME_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(button)
        let value = button.value as? String
        let expected = selected ? "1" : "0"
        XCTAssertEqual(value, expected, "Expected 'Automatic Theme' button selected=\(selected), but got \(String(describing: value))")
        XCTAssertEqual(button.isSelected, selected, "Expected 'Automatic Theme' button isSelected=\(selected)")
    }

    func assertLightThemeSelected(_ selected: Bool = true) {
        let button = sel.LIGHT_THEME_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(button)
        let value = button.value as? String
        let expected = selected ? "1" : "0"
        XCTAssertEqual(value, expected, "Expected 'Light Theme' button selected=\(selected), but got \(String(describing: value))")
        XCTAssertEqual(button.isSelected, selected, "Expected 'Light Theme' button isSelected=\(selected)")
    }

    func assertDarkThemeSelected(_ selected: Bool = true) {
        let button = sel.DARK_THEME_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(button)
        let value = button.value as? String
        let expected = selected ? "1" : "0"
        XCTAssertEqual(value, expected, "Expected 'Dark Theme' button selected=\(selected), but got \(String(describing: value))")
        XCTAssertEqual(button.isSelected, selected, "Expected 'Dark Theme' button isSelected=\(selected)")
    }

    func selectDarkTheme() {
        let button = sel.DARK_THEME_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(button)
        button.waitAndTap()
    }

    func selectLightTheme() {
        let button = sel.LIGHT_THEME_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(button)
        button.waitAndTap()
    }

    func selectAutomaticTheme() {
        let button = sel.AUTOMATIC_THEME_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(button)
        button.waitAndTap()
    }

    func tapBackToSettings() {
        guard !app.navigationBars["Settings"].exists else { return }
        // On iPhone Duo the back button lives in a toolbar, not the navigation bar.
        let backButton = BaseTestCase().iPhoneDuo()
            ? app.buttons["BackButton"].firstMatch
            : app.navigationBars.element(boundBy: 0).buttons.element(boundBy: 0)
        BaseTestCase().mozWaitElementHittable(element: backButton, timeout: TIMEOUT)
        backButton.tap()
        BaseTestCase().mozWaitForElementToExist(app.navigationBars["Settings"])
        BaseTestCase().mozWaitForElementToExist(app.buttons["Done"])
    }

    func navigateToAutofillPasswordSettings() {
        let settingsTable = sel.SETTINGS_TABLE.element(in: app)
        let cell = settingsTable.cells[sel.AUTOFILLS_PASSWORDS_CELL.value]
        BaseTestCase().mozWaitForElementToExist(cell)
        cell.waitAndTap()
    }

    func waitForBlockImagesSwitch() -> XCUIElement {
        let sw = app.otherElements.tables.cells.switches[sel.BLOCK_IMAGES_SWITCH_TITLE.value]
        BaseTestCase().mozWaitForElementToExist(sw)
        return sw
    }

    func assertShowImagesState(showImages: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        let noImageStatusSwitch = app.otherElements.tables.cells.switches[sel.NO_IMAGE_MODE_STATUS_SWITCH.value]
        BaseTestCase().mozWaitForElementToExist(noImageStatusSwitch)

        let expectedValue = showImages ? "0" : "1"
        let actualValue = noImageStatusSwitch.value as? String

        XCTAssertEqual(
            actualValue,
            expectedValue,
            "Image display state is incorrect. Expected \(expectedValue) but got \(actualValue ?? "nil")",
            file: file,
            line: line
        )
    }

    func openTranslationSettings() {
        BaseTestCase().mozWaitForElementToExist(translationCell)
        translationCell.waitAndTap()
    }

    func openAIControlsSettings() {
        let cell = app.tables.cells[AccessibilityIdentifiers.Settings.AIControls.title]
        BaseTestCase().scrollToElement(cell)
        cell.waitAndTap()
    }

    func assertSummarizeSettingsIsInGeneralSection(timeout: TimeInterval = TIMEOUT) {
        assertCellIsInGeneralSection(sel.SUMMARIZE_CELL, timeout: timeout)
    }

    /// Asserts the Quick Answers row is under the General header and shows "On" or "Off" on its right.
    func assertQuickAnswersSettingsIsInGeneralSection(isOn: Bool, timeout: TimeInterval = TIMEOUT) {
        assertCellIsInGeneralSection(sel.QUICK_ANSWERS_CELL, timeout: timeout)
        let status: String = isOn ? .QuickAnswers.Settings.StatusOn : .QuickAnswers.Settings.StatusOff
        BaseTestCase().mozWaitForElementToExist(sel.quickAnswersCellStatus(status).element(in: app))
    }

    func openQuickAnswersSettings() {
        BaseTestCase().scrollToElement(quickAnswersCell)
        quickAnswersCell.waitAndTap()
    }

    private func assertCellIsInGeneralSection(_ cellSelector: Selector, timeout: TimeInterval) {
        let cell = cellSelector.element(in: app)
        let header = sel.GENERAL_SECTION_HEADER.element(in: app)
        BaseTestCase().mozWaitForElementToExist(sel.SETTINGS_TABLE.element(in: app))
        BaseTestCase().mozWaitForElementToExist(cell)
        BaseTestCase().mozWaitForElementToExist(header)

        // Each frame comes from its own snapshot, so poll until the table stops moving after launch
        let isBelowHeader = NSPredicate { _, _ in cell.isBelow(element: header) }
        let expectation = XCTNSPredicateExpectation(predicate: isBelowHeader, object: nil)
        XCTAssertEqual(
            XCTWaiter().wait(for: [expectation], timeout: timeout),
            .completed,
            "'\(cellSelector.description)' (\(cell.frame)) is not below the General header (\(header.frame))"
        )
    }

    func openSummarizeSettings() {
        BaseTestCase().scrollToElement(summarizeCell)
        summarizeCell.waitAndTap()
    }

    func assertTranslationSettingsDoesNotExist() {
        BaseTestCase().mozWaitForElementToNotExist(translationCell)
    }

    private var closePrivateTabsSwitch: XCUIElement {
        let settingTable = sel.SETTINGS_TABLE.element(in: app)
        let toggle = sel.CLOSE_PRIVATE_TABS_SWITCH.value
        return settingTable.cells.switches[toggle]
    }

    func disableClosePrivateTabs() {
        setClosePrivateTabs(on: false)
    }

    func enableClosePrivateTabs() {
        setClosePrivateTabs(on: true)
    }

    private func setClosePrivateTabs(on: Bool) {
        setSwitch(closePrivateTabsSwitch, on: on, name: "Close Private Tabs")
    }

    /// Turns on Block Ads from the Browsing settings page.
    func enableAdBlocker() {
        setSwitch(sel.AD_BLOCKER_SWITCH.element(in: app), on: true, name: "Ad Blocker")
    }

    /// XCUITest can retry a tap that already registered, which toggles the switch straight back, so
    /// the value is re-checked and corrected rather than toggled once.
    private func setSwitch(_ switchElement: XCUIElement, on: Bool, name: String, attempts: Int = 3) {
        let expected = on ? "1" : "0"
        BaseTestCase().mozWaitForElementToExist(switchElement)
        BaseTestCase().scrollToElement(switchElement)
        for _ in 0..<attempts {
            if switchElement.value as? String == expected { break }
            switchElement.waitAndTap()
            _ = switchValueSettles(switchElement, to: expected)
        }
        XCTAssertTrue(switchValueSettles(switchElement, to: expected),
                      "The \(name) switch did not settle on \(expected)")
    }

    private func switchValueSettles(_ element: XCUIElement, to expected: String, timeout: TimeInterval = 2) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if element.value as? String == expected { return true }
            usleep(10000)
        } while Date() < deadline
        return false
    }

    func navigateToSearchSettings() {
        let searchCell = sel.SEARCH_CELL.element(in: app)
        BaseTestCase().mozWaitForElementToExist(searchCell)
        searchCell.waitAndTap()
    }
}
