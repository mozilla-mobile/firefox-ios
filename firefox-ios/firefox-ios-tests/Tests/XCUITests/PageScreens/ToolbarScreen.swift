// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class ToolbarScreen {
    private let app: XCUIApplication
    private let sel: ToolbarSelectorsSet

    init(app: XCUIApplication, selectors: ToolbarSelectorsSet = ToolbarSelectors()) {
        self.app = app
        self.sel = selectors
    }

    private var tabsButton: XCUIElement { sel.TABS_BUTTON.element(in: app) }
    private var newTabButton: XCUIElement { sel.NEW_TAB_BUTTON.element(in: app)}
    private var forwardButton: XCUIElement { sel.FORWARD_BUTTON.element(in: app)}
    private var backButton: XCUIElement { sel.BACK_BUTTON.element(in: app)}
    private var tabToolbarMenuButton: XCUIElement { sel.TABTOOLBAR_MENUBUTTON.element(in: app) }
    private var shareButton: XCUIElement { sel.SHARE_BUTTON.element(in: app) }
    private var homeButton: XCUIElement { sel.HOME_BUTTON.element(in: app) }
    private var translateButton: XCUIElement { sel.TRANSLATE_BUTTON.element(in: app) }
    private var translateLoadingButton: XCUIElement { sel.TRANSLATE_LOADING_BUTTON.element(in: app) }
    private var translateActiveButton: XCUIElement { sel.TRANSLATE_ACTIVE_BUTTON.element(in: app) }
    private var translateLanguageEnglishOption: XCUIElement { sel.TRANSLATE_LANGUAGE_ENGLISH_OPTION.element(in: app) }
    private var summarizeButton: XCUIElement { sel.SUMMARIZE_BUTTON.element(in: app) }
    private var summarizeContextualHint: XCUIElement { sel.SUMMARIZE_CONTEXTUAL_HINT.element(in: app) }
    private var googleLensTipTitle: XCUIElement { sel.GOOGLE_LENS_TIP_TITLE.element(in: app) }
    private var googleLensButton: XCUIElement { sel.GOOGLE_LENS_BUTTON.element(in: app) }
    private var googleLensTakePhotoAction: XCUIElement { sel.GOOGLE_LENS_TAKE_PHOTO_ACTION.element(in: app) }
    private var googleLensPhotoLibraryAction: XCUIElement { sel.GOOGLE_LENS_PHOTO_LIBRARY_ACTION.element(in: app) }

    func assertSettingsButtonExists(timeout: TimeInterval = TIMEOUT) {
        let settingsButton = sel.SETTINGS_MENU_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(settingsButton, timeout: timeout)
    }

    func tapSettingsMenuButton() {
        let settingsButton = sel.SETTINGS_MENU_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(settingsButton)
        settingsButton.waitAndTap()
    }

    /// Opens Settings from the toolbar menu.
    func openSettingsFromMenu() {
        tapSettingsMenuButton()
        MainMenuScreen(app: app).tapSettings()
    }

    func assertTabsButtonExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(tabsButton)
    }

    func assertToolbarIsVisible(timeout: TimeInterval = TIMEOUT) {
        let settingsButton = sel.SETTINGS_MENU_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(settingsButton, timeout: timeout)
        XCTAssertTrue(settingsButton.isHittable, "The toolbar is not visible")
        BaseTestCase().mozWaitForElementToExist(tabsButton, timeout: timeout)
        XCTAssertTrue(tabsButton.isHittable, "The toolbar is not visible")
    }

    func pressTabsButton(duration: TimeInterval) {
        tabsButton.press(forDuration: duration)
    }

    func assertTabsOpened(expectedCount: Int) {
        BaseTestCase().mozWaitForElementToExist(tabsButton)

        guard let tabsOpen = tabsButton.value as? String, tabsOpen == "\(expectedCount)" else {
            XCTFail("Tabs button counter is not showing the correct count. Expected: \(expectedCount)")
            return
        }
    }

    func tapOnTabsButton() {
        tabsButton.waitAndTap()
    }

    func openTabTray() {
        tabsButton.waitAndTap()
        TabTrayScreen(app: app).assertNewTabButtonExist()
    }

    func openNewTabFromTabTray() {
        tabsButton.waitAndTap()
        let newTabInTray = app.buttons[AccessibilityIdentifiers.TabTray.newTabButton]
        BaseTestCase().mozWaitForElementToExist(newTabInTray)
        newTabInTray.waitAndTap()
    }

    func assertNewTabButtonExists() {
        BaseTestCase().mozWaitForElementToExist(newTabButton)
    }

    func assertSearchButtonLabel(_ label: String, timeout: TimeInterval = TIMEOUT) {
        let searchButton = sel.SEARCH_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(searchButton, timeout: timeout)
        XCTAssertEqual(searchButton.label, label)
    }

    /// Polls before failing, as the counter settles asynchronously after a tab is added or restored.
    func assertTabsButtonValue(expectedCount: String, message: String? = nil) {
        BaseTestCase().mozWaitForElementToExist(tabsButton)
        guard !tabsButtonHasValue(expectedCount) else { return }
        let actual = tabsButton.value as? String ?? "none"
        XCTFail("\(message ?? "Unexpected number of open tabs"). Expected \(expectedCount), found \(actual)")
    }

    func tabsButtonHasValue(_ expectedCount: String, timeout: TimeInterval = TIMEOUT) -> Bool {
        guard BaseTestCase().mozWaitForElementToExist(tabsButton, timeout: timeout, failOnTimeout: false)
        else { return false }
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", expectedCount),
            object: tabsButton
        )
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    func pressBackButton(duration: TimeInterval) {
        BaseTestCase().mozWaitForElementToExist(backButton)
        backButton.press(forDuration: duration)
    }

    func pressForwardButton(duration: TimeInterval) {
        let forward = sel.FORWARD_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(forward)
        forward.press(forDuration: duration)
    }

    func waitUntilBackButtonHittable(timeout: TimeInterval = 2.0) {
        BaseTestCase().mozWaitElementHittable(element: backButton, timeout: timeout)
    }

    func assertBackButtonExists() {
        BaseTestCase().mozWaitForElementToExist(backButton)
    }

	func assertForwardButtonExists() {
		BaseTestCase().mozWaitForElementToExist(forwardButton)
	}

    func tapBackButton() {
        backButton.waitAndTap()
    }

    func assertBackButtonIsDisabled() {
        XCTAssertFalse(backButton.isEnabled, "Expected Back button to be disabled")
    }

    func assertTabToolbarMenuButtonExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(tabToolbarMenuButton, timeout: timeout)
    }

    func assertMultipleTabsOpen() {
        BaseTestCase().mozWaitForElementToExist(tabsButton)
        let value = tabsButton.value as? String
        XCTAssertNotEqual(
            value,
            "1",
            "Expected several tabs to be open, but found only one."
        )
    }

    func openBrowserMenu() {
        tabToolbarMenuButton.waitAndTap()
    }

    func assertTabToolbarMenuExists() {
        BaseTestCase().mozWaitForElementToExist(tabToolbarMenuButton)
    }

    func tapReloadButton() {
        sel.RELOAD_BUTTON.element(in: app).waitAndTap()
    }

    /// Long-presses Reload and taps Request Desktop/Mobile Site, retrying the press once.
    /// Content blocker reloads swap Reload for Stop mid-press: https://github.com/mozilla-mobile/firefox-ios/issues/35933
    func toggleRequestDesktopSiteFromReloadMenu() {
        let requestDesktopSiteMenuItem = ContextMenuSelectors().REQUEST_DESKTOP_SITE.element(in: app)
        longPressReloadUntilMenuItemExists(requestDesktopSiteMenuItem)
        requestDesktopSiteMenuItem.waitAndTap()
    }

    /// Long-presses Reload and taps Reload With/Without Tracking Protection, retrying the press once.
    /// The safelist toggle reloads the tab seconds later, mid-press: https://github.com/mozilla-mobile/firefox-ios/issues/35933
    func reloadTrackingProtectionFromReloadMenu(expectedLabel: String) {
        let menuItem = ContextMenuSelectors().RELOAD_TRACKING_PROTECTION.element(in: app)
        longPressReloadUntilMenuItemExists(menuItem)
        XCTAssertEqual(menuItem.label, expectedLabel)
        menuItem.waitAndTap()
    }

    /// Long-presses Reload until `menuItem` shows, pressing a second time if the first press opened no menu.
    private func longPressReloadUntilMenuItemExists(_ menuItem: XCUIElement) {
        let reloadButton = sel.RELOAD_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(reloadButton)
        reloadButton.press(forDuration: 1)
        if !BaseTestCase().mozWaitForElementToExist(menuItem, timeout: TIMEOUT_PICKER_PROBE, failOnTimeout: false) {
            BaseTestCase().mozWaitForElementToExist(reloadButton)
            reloadButton.press(forDuration: 1)
        }
        BaseTestCase().mozWaitForElementToExist(menuItem)
    }

    func assertMenuButtonIsBetweenForwardAndTabsButtons() {
        let menuButton = sel.SETTINGS_MENU_BUTTON.element(in: app)
        BaseTestCase().waitForElementsToExist([forwardButton, menuButton, tabsButton])
        XCTAssertTrue(
            menuButton.isRightOf(rightElement: forwardButton),
            "The menu button is not right of the forward button"
        )
        XCTAssertTrue(
            menuButton.isLeftOf(rightElement: tabsButton),
            "The menu button is not left of the tabs button"
        )
    }

    func getToolbarSettingsMenuButtonElement() -> XCUIElement {
        let settingMenuButton = sel.SETTINGS_MENU_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(settingMenuButton, timeout: TIMEOUT)
        return settingMenuButton
    }

    func tapShareButton() {
        shareButton.waitAndTap()
    }

    func tapOnNewTabButton() {
        newTabButton.waitAndTap()
    }

    func tapHomeButton() {
        homeButton.waitAndTap()
    }

    // MARK: - Summarize Button

    /// The button appears only once the page has been checked for summarization, which happens
    /// asynchronously after load, hence the long default timeout.
    func assertSummarizeButtonExists(timeout: TimeInterval = TIMEOUT_LONG) {
        BaseTestCase().mozWaitForElementToExist(summarizeButton, timeout: timeout)
    }

    func longPressSummarizeButton() {
        BaseTestCase().mozWaitForElementToExist(summarizeButton)
        summarizeButton.press(forDuration: 1.5)
    }

    func assertSummarizeContextualHintIsDisplayed(timeout: TimeInterval = TIMEOUT_LONG) {
        BaseTestCase().mozWaitForElementToExist(summarizeContextualHint, timeout: timeout)
        XCTAssertNotNil(closeButton(nextTo: summarizeContextualHint), "The contextual hint has no \"x\" button")
    }

    func assertGoogleLensButtonExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(googleLensButton, timeout: timeout)
    }

    func assertGoogleLensButtonDoesNotExist(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToNotExist(googleLensButton, timeout: timeout)
    }

    func tapGoogleLensButton() {
        googleLensButton.waitAndTap()
    }

    /// The rows are counted through the identifier prefix they share, so an extra Lens action fails the count.
    func assertGoogleLensMenuShowsOnlyPhotoOptions() {
        let titles = String.AddressToolbar.GoogleLens.ContextMenu.self
        BaseTestCase().waitForElementsToExist([googleLensPhotoLibraryAction, googleLensTakePhotoAction])
        XCTAssertEqual(googleLensPhotoLibraryAction.label, titles.PhotoLibraryActionTitle)
        XCTAssertEqual(googleLensTakePhotoAction.label, titles.TakePhotoActionTitle)
        XCTAssertEqual(
            sel.GOOGLE_LENS_MENU_ACTIONS.query(in: app).count,
            2,
            "The Google Lens menu should have exactly two rows"
        )
    }

    /// TipKit shows this tip once per simulator, the first time the address bar is focused, and it stays
    /// up after the page loads, which keeps other contextual hints from being presented.
    /// Returns whether the tip was dismissed.
    @discardableResult
    func dismissGoogleLensTipIfPresented() -> Bool {
        return dismissTipIfPresented(titled: googleLensTipTitle)
    }

    /// Closes the TipKit tip whose title is `title` with its "x", if it shows within a short probe.
    /// Returns whether the tip was dismissed.
    @discardableResult
    func dismissTipIfPresented(titled title: XCUIElement) -> Bool {
        guard title.mozWaitForElementToExist(timeout: TIMEOUT_PICKER_PROBE, failOnTimeout: false) else {
            return false
        }
        // The iPad popover ignores taps on its "x", so fall back to tapping outside the tip
        closeButton(nextTo: title)?.tap()
        if !BaseTestCase().mozWaitForElementToNotExist(title,
                                                       timeout: TIMEOUT_PICKER_PROBE,
                                                       failOnTimeout: false) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)).tap()
            BaseTestCase().mozWaitForElementToNotExist(title)
        }
        return true
    }

    /// Tapping the hint's text leaves it open, so it is closed with its "x" button.
    func closeSummarizeContextualHint() {
        BaseTestCase().mozWaitForElementToExist(summarizeContextualHint)
        closeButton(nextTo: summarizeContextualHint)?.tap()
    }

    /// iPad tabs and the address bar also have "Close" buttons, so pick the nearest one on the
    /// hint's text rows, to the right of the text.
    private func closeButton(nextTo text: XCUIElement) -> XCUIElement? {
        let textFrame = text.frame
        return sel.CONTEXTUAL_HINT_CLOSE_BUTTON.query(in: app).allElementsBoundByIndex
            .filter { button in
                let center = CGPoint(x: button.frame.midX, y: button.frame.midY)
                return center.x > textFrame.minX && (textFrame.minY...textFrame.maxY).contains(center.y)
            }
            .min { abs($0.frame.midX - textFrame.maxX) < abs($1.frame.midX - textFrame.maxX) }
    }

    func assertSummarizeContextualHintIsDismissed() {
        BaseTestCase().mozWaitForElementToNotExist(summarizeContextualHint)
    }

    // MARK: - Translate Button
    enum TranslationButtonType {
        case inactive
        case loading
        case active
    }

    func tapTranslateButton(with mode: TranslationButtonType) {
        switch mode {
        case .inactive:
            translateButton.waitAndTap()
        case .loading:
            translateLoadingButton.waitAndTap()
        case .active:
            translateActiveButton.waitAndTap()
        }
    }

    /// Share and translate are the address bar's leading page actions, laid out side by side in that order.
    func assertTranslateButtonIsNextToShareButton() {
        BaseTestCase().waitForElementsToExist([shareButton, translateButton])
        XCTAssertTrue(translateButton.isRightOf(rightElement: shareButton), "Translate button should be right of share")
        XCTAssertEqual(
            shareButton.frame.midY,
            translateButton.frame.midY,
            accuracy: 2,
            "Translate and share buttons should be on the same row"
        )
    }

    func longPressTranslateButton(with mode: TranslationButtonType = .inactive, duration: TimeInterval = 1.5) {
        let button: XCUIElement
        switch mode {
        case .inactive:
            button = translateButton
        case .loading:
            button = translateLoadingButton
        case .active:
            button = translateActiveButton
        }
        BaseTestCase().mozWaitForElementToExist(button)
        button.press(forDuration: duration)
    }

    /// Checks the picker lists exactly one target language between its title and "Preferred Languages…".
    func assertTranslationLanguagePickerShowsSingleLanguage(_ languageOption: String) {
        let title = sel.TRANSLATE_LANGUAGE_PICKER_TITLE.value
        waitForTranslationLanguagePicker(titled: title)
        BaseTestCase().waitForElementsToExist([
            sel.translateLanguagePickerOption(languageOption, inPickerTitled: title).element(in: app),
            sel.TRANSLATE_PREFERRED_LANGUAGES_OPTION.element(in: app)
        ])
        let languageOptions = sel.translateLanguagePickerLanguageOptions(inPickerTitled: title).query(in: app)
        XCTAssertEqual(languageOptions.count, 1, "Expected only '\(languageOption)' as a target language")
    }

    /// Checks the picker shown for a translated page: "Page Translated to …", "Show Original",
    /// the remaining preferred languages and "Preferred Languages…".
    func assertActiveTranslationLanguagePicker(translatedTo language: String, otherLanguages: [String]) {
        let title = String(format: String.Translations.LanguagePicker.PageTranslatedTitle, language)
        waitForTranslationLanguagePicker(titled: title)
        let options = [sel.TRANSLATE_SHOW_ORIGINAL_OPTION.value] + otherLanguages
            + [sel.TRANSLATE_PREFERRED_LANGUAGES_OPTION.value]
        BaseTestCase().waitForElementsToExist(
            options.map { sel.translateLanguagePickerOption($0, inPickerTitled: title).element(in: app) }
        )
    }

    func tapShowOriginal() {
        sel.TRANSLATE_SHOW_ORIGINAL_OPTION.element(in: app).waitAndTap()
    }

    func assertTranslationLanguagePickerIsDismissed() {
        BaseTestCase().mozWaitForElementToNotExist(sel.TRANSLATE_PREFERRED_LANGUAGES_OPTION.element(in: app))
    }

    /// The picker's element type differs on iOS 17 (see actionSheet(titled:)), so wait for its title before scoping to it.
    private func waitForTranslationLanguagePicker(titled title: String) {
        BaseTestCase().mozWaitForElementToExist(sel.translateLanguagePickerTitle(title).element(in: app))
    }

    /// Selects English in the translation language picker action sheet when it is shown.
    /// The picker only appears when the language picker feature is enabled and multiple
    /// target languages are available, so this is a no-op when the sheet doesn't show.
    /// The probe is short on purpose: waiting the full TIMEOUT lets the translation finish before the
    /// caller can observe the spinner.
    func selectTranslationLanguageIfPresented(timeout: TimeInterval = TIMEOUT_PICKER_PROBE) {
        if translateLanguageEnglishOption.mozWaitForElementToExist(timeout: timeout, failOnTimeout: false) {
            translateLanguageEnglishOption.waitAndTap()
        }
    }

    /// The spinner is transient and a fast translation can pass through it between UI samples, so the
    /// active button counts too.
    func assertTranslationInProgressOrCompleted(timeout: TimeInterval = TIMEOUT) {
        guard !translateLoadingButton.mozWaitForElementToExist(timeout: timeout, failOnTimeout: false) else {
            return
        }
        BaseTestCase().mozWaitForElementToExist(translateActiveButton, timeout: timeout)
    }

    func assertTranslateButtonExists(with mode: TranslationButtonType, timeout: TimeInterval = TIMEOUT) {
        switch mode {
        case .inactive:
            BaseTestCase().mozWaitForElementToExist(translateButton, timeout: timeout)
        case .loading:
            BaseTestCase().mozWaitForElementToExist(translateLoadingButton, timeout: timeout)
        case .active:
            BaseTestCase().mozWaitForElementToExist(translateActiveButton, timeout: timeout)
        }
    }

    /// Gates on the loading spinner disappearing (translation done) before asserting the active
    /// button, since translation is network-bound and can take much longer than a normal UI wait.
    func waitForTranslateButtonToBecomeActive() {
        let base = BaseTestCase()
        base.mozWaitForElementToNotExist(translateLoadingButton, timeout: TRANSLATION_TIMEOUT)
        base.mozWaitForElementToExist(translateActiveButton)
    }

    func assertTranslateButtonDoesNotExist(with mode: TranslationButtonType) {
        switch mode {
        case .inactive:
            BaseTestCase().mozWaitForElementToNotExist(translateButton)
        case .loading:
            BaseTestCase().mozWaitForElementToNotExist(translateLoadingButton)
        case .active:
            BaseTestCase().mozWaitForElementToNotExist(translateActiveButton)
        }
    }
}
