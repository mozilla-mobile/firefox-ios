// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class BrowserScreen {
    private let app: XCUIApplication
    private let sel: BrowserSelectorsSet

    init(app: XCUIApplication, selectors: BrowserSelectorsSet = BrowserSelectors()) {
        self.app = app
        self.sel = selectors
    }

    private var addressBar: XCUIElement { sel.ADDRESS_BAR.element(in: app) }
	private var searchEngineLogo: XCUIElement { sel.SEARCH_ENGINE_LOGO.element(in: app) }
    private var cancelButton: XCUIElement { sel.CANCEL_BUTTON_URL_BAR.element(in: app) }
    private var bookText: XCUIElement { sel.BOOK_OF_MOZILLA_TEXT.element(in: app) }
    private var bookTextInTable: XCUIElement { sel.BOOK_OF_MOZILLA_TEXT_IN_TABLE.element(in: app) }
    private var clearButton: XCUIElement { sel.CLEAR_TEXT_BUTTON.element(in: app) }
    private var openDesignatedURLButton: XCUIElement { sel.OPEN_DESIGNATED_URL_BUTTON.element(in: app) }

    func assertAddressBarContains(value: String, timeout: TimeInterval = TIMEOUT) {
        let addressBar = sel.ADDRESS_BAR.element(in: app)
        BaseTestCase().mozWaitForValueContains(addressBar, value: value, timeout: timeout)
    }

    /// Non-failing variant of `assertAddressBarContains`, for callers that retry when the page did not load.
    func addressBarContains(_ value: String, timeout: TimeInterval = TIMEOUT) -> Bool {
        let addressBar = sel.ADDRESS_BAR.element(in: app)
        let predicate = NSPredicate(format: "value CONTAINS %@", value)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: addressBar)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    func assertAddressBarDoesNotContain(_ value: String) {
        let current = getAddressBarElement().value as? String ?? ""
        XCTAssertFalse(current.contains(value), "The address bar should not contain '\(value)', found '\(current)'")
    }

    /// Exact-match variant of `assertAddressBarContains`. Needed when the point of the assertion is
    /// that the toolbar shows *only* the domain: a substring check on the domain also passes when
    /// the full URL is displayed, so it could never catch the difference.
    func assertAddressBarValueEquals(_ expected: String, timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(addressBar, timeout: timeout)
        let predicate = NSPredicate(format: "value == %@", expected)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: addressBar)
        guard XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed else {
            XCTFail("Expected the address bar to show '\(expected)', found '\(addressBar.value as? String ?? "nil")'")
            return
        }
    }

    /// Negative variant of `assertAddressBarValueEquals`: waits for `expected`, then checks it holds for
    /// `stableDuration`, so a late inline autocompletion still fails the check.
    func assertAddressBarValueStaysEqual(_ expected: String, for stableDuration: TimeInterval = 2) {
        assertAddressBarValueEquals(expected)
        let changes = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", expected),
                                                object: addressBar)
        changes.isInverted = true
        guard XCTWaiter().wait(for: [changes], timeout: stableDuration) == .completed else {
            XCTFail("Expected the address bar to stay '\(expected)', found '\(addressBar.value as? String ?? "nil")'")
            return
        }
    }

    /// Typing over a selected URL replaces it, so the field starts with `typedText`, possibly followed by an
    /// inline autocompletion, and none of `previousValue` is left.
    func assertAddressBarReplaced(_ previousValue: String, byTyping typedText: String, timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(addressBar, timeout: timeout)
        let predicate = NSPredicate(format: "value BEGINSWITH %@ AND NOT (value CONTAINS %@)", typedText, previousValue)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: addressBar)
        guard XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed else {
            XCTFail("Expected '\(typedText)' to replace '\(previousValue)', found '\(addressBar.value as? String ?? "nil")'")
            return
        }
    }

    func assertSearchEngineLogoExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(searchEngineLogo, timeout: timeout)
        XCTAssertTrue(searchEngineLogo.isLeftOf(rightElement: addressBar))
    }

    func handleHumanVerification() {
        let checkboxValidation = app.webViews["Web content"].staticTexts["Verify you are human"]
        if checkboxValidation.exists {
            checkboxValidation.waitAndTap()
        }
    }

    // Reads the adblock-tester.com score banner (e.g. "38 points out of 100 (11 services, 22
    // checks)") and returns the leading number.
    func adblockTesterScore(timeout: TimeInterval = TIMEOUT) -> Int {
        let scoreElement = app.webViews.otherElements.matching(
            NSPredicate(format: "label CONTAINS[c] 'points out of 100'")
        ).firstMatch
        BaseTestCase().mozWaitForElementToExist(scoreElement, timeout: timeout)

        guard let match = scoreElement.label.range(of: #"^\d+"#, options: .regularExpression) else {
            XCTFail("Could not parse a leading score number from label: \(scoreElement.label)")
            return 0
        }
        return Int(scoreElement.label[match]) ?? 0
    }

    func tapBackButton() {
        let backButton = sel.BACK_BUTTON.element(in: app)
        backButton.waitAndTap()
    }

    func assertAutofillOptionNotAvailable(
            forFieldsCount count: Int,
            autofillButtonID: String,
            timeout: TimeInterval = TIMEOUT) {
        let textFieldsQuery = app.webViews.textFields
        let addressAutofillButton = app.buttons[autofillButtonID]

        for index in 0..<count {
            let textField = textFieldsQuery.element(boundBy: index)

            BaseTestCase().mozWaitForElementToExist(textField)
            textField.waitAndTap()

            BaseTestCase().mozWaitForElementToNotExist(addressAutofillButton, timeout: timeout)
        }
    }

    private func userAgentText(_ text: String) -> XCUIElement {
        let pred = NSPredicate(
            format: "elementType == %d AND label == %@",
            XCUIElement.ElementType.staticText.rawValue,
            text
        )
        return app.webViews.descendants(matching: .staticText).matching(pred).firstMatch
    }

    private func assertUserAgentTextExists(_ text: String, timeout: TimeInterval = TIMEOUT) {
        let element = userAgentText(text)
        BaseTestCase().mozWaitForElementToExist(element, timeout: timeout)
        XCTAssertTrue(element.exists, "Expected UA text '\(text)' was not found in the web view.")
    }

    /// Asserts the page renders dark (Website Dark Mode on) or light, judged by the web view's average luminance.
    func assertWebContentIs(dark isDark: Bool, timeout: TimeInterval = TIMEOUT) {
        let webView = sel.WEB_VIEW.element(in: app)
        BaseTestCase().mozWaitForElementToExist(webView, timeout: timeout)
        let matches = webView.waitForLuminance(timeout: timeout) { isDark ? $0 < 0.35 : $0 > 0.65 }
        let expected = isDark ? "dark" : "light"
        XCTAssertTrue(matches, "The web content should be \(expected), luminance: \(webView.averageLuminance())")
    }

    /// Loads a UA test page and asserts the mobile UA, retrying once: a fresh-profile content blocker reload
    /// cancels the first navigation. Remove the retry once https://github.com/mozilla-mobile/firefox-ios/issues/35933 is fixed.
    func navigateToURLAndAssertMobileUserAgent(_ url: String, timeout: TimeInterval = TIMEOUT) {
        navigateToURL(url)
        let mobileUserAgent = userAgentText("MOBILE_UA")
        if BaseTestCase().mozWaitForElementToExist(mobileUserAgent, timeout: timeout, failOnTimeout: false) {
            return
        }
        navigateToURL(url)
        assertMobileUserAgentIsDisplayed(timeout: timeout)
    }

    /// Loads the Example Domain test page and asserts it, retrying once for the same reason as
    /// `navigateToURLAndAssertMobileUserAgent` (https://github.com/mozilla-mobile/firefox-ios/issues/35933).
    func navigateToURLAndAssertExampleDomain(_ url: String, timeout: TimeInterval = TIMEOUT) {
        navigateToURL(url)
        if exampleDomainTextExists(timeout: timeout) {
            return
        }
        navigateToURL(url)
        assertExampleDomainTextExists(timeout: timeout)
    }

    /// Loads the Book of Mozilla test page and asserts it, retrying once for the same reason as
    /// `navigateToURLAndAssertMobileUserAgent` (https://github.com/mozilla-mobile/firefox-ios/issues/35933).
    func navigateToURLAndAssertBookOfMozilla(_ url: String, timeout: TimeInterval = TIMEOUT) {
        navigateToURL(url)
        if bookOfMozillaPageContentExists(timeout: timeout) {
            return
        }
        navigateToURL(url)
        assertBookOfMozillaPageDisplayed(timeout: timeout)
    }

    /// Loads `url` and, once loading finished (so a same-text page already in the tab can't pass), asserts `text`.
    /// Retries once like `navigateToURLAndAssertMobileUserAgent` (https://github.com/mozilla-mobile/firefox-ios/issues/35933).
    func openURLAndAssertPageText(_ url: String, text: String, timeout: TimeInterval = TIMEOUT) {
        let pageText = sel.webViewText(text).element(in: app)
        let reloadButton = ToolbarSelectors().RELOAD_BUTTON.element(in: app)
        openURL(url)
        if BaseTestCase().mozWaitForElementToExist(reloadButton, timeout: timeout, failOnTimeout: false),
           BaseTestCase().mozWaitForElementToExist(pageText, timeout: timeout, failOnTimeout: false) {
            return
        }
        openURL(url)
        BaseTestCase().mozWaitForElementToExist(reloadButton, timeout: timeout)
        BaseTestCase().mozWaitForElementToExist(pageText, timeout: timeout)
    }

    /// Loads `url` and asserts the address bar shows `host`, retrying once for the same reason as
    /// `navigateToURLAndAssertMobileUserAgent` (https://github.com/mozilla-mobile/firefox-ios/issues/35933).
    func navigateToURLAndAssertAddressBarContains(_ url: String, host: String, timeout: TimeInterval = TIMEOUT) {
        navigateToURL(url)
        if addressBarContains(host, timeout: timeout) {
            return
        }
        navigateToURL(url)
        assertAddressBarContains(value: host, timeout: timeout)
    }

    func assertDesktopUserAgentIsDisplayed(timeout: TimeInterval = TIMEOUT) {
        assertUserAgentTextExists("DESKTOP_UA", timeout: timeout)
    }

    func assertMobileUserAgentIsDisplayed(timeout: TimeInterval = TIMEOUT) {
        assertUserAgentTextExists("MOBILE_UA", timeout: timeout)
    }

    enum SiteLayoutMode {
        case desktop
        case mobile
    }

    // No one magic heuristic to determine desktop vs mobile layout, so we hardcode some
    // known characteristics of the test websites.
    func assertLayout(_ mode: SiteLayoutMode, timeout: TimeInterval = TIMEOUT) {
        let currentURL = (addressBar.value as? String) ?? ""
        let element: XCUIElement

        if mode == .desktop, currentURL.contains("google.com"), !currentURL.contains("news.google.com") {
            element = app.webViews.buttons["I'm Feeling Lucky"]
        } else if mode == .mobile, currentURL.contains("amazon.com") {
            element = app.webViews.buttons["Open All Categories Menu"]
        } else if mode == .desktop {
            let pred = NSPredicate(format: "label BEGINSWITH 'Horizontal scroll bar,' AND NOT (label CONTAINS '1 page')")
            element = app.webViews.descendants(matching: .any).matching(pred).firstMatch
        } else {
            element = app.webViews.descendants(matching: .any)
                .matching(NSPredicate(format: "label == 'Horizontal scroll bar, 1 page'")).firstMatch
        }

        BaseTestCase().mozWaitForElementToExist(element, timeout: timeout)
    }

    func tapDownloadsToastButton() {
        let downloadsButton = sel.DOWNLOADS_TOAST_BUTTON.element(in: app)
        downloadsButton.waitAndTap()
    }

    func assertMozillaPageLoaded(urlField: XCUIElement) {
        BaseTestCase().mozWaitForElementToExist(sel.MENU_BUTTON.element(in: app))
        BaseTestCase().mozWaitForElementToExist(sel.STATIC_TEXT_MOZILLA.element(in: app))
        BaseTestCase().mozWaitForValueContains(urlField, value: "mozilla.org")
    }

    func assertExampleDomainLoaded(urlField: XCUIElement) {
        BaseTestCase().mozWaitForElementToExist(sel.STATIC_TEXT_EXAMPLE_DOMAIN.element(in: app))
        BaseTestCase().mozWaitForValueContains(urlField, value: "example.com")
    }

    func exampleDomainTextExists(timeout: TimeInterval = TIMEOUT) -> Bool {
        webViewShowsText(containing: sel.STATIC_TEXT_EXAMPLE_DOMAIN.value, timeout: timeout)
    }

    func bookOfMozillaPageContentExists(timeout: TimeInterval = TIMEOUT) -> Bool {
        webViewShowsText(containing: sel.BOOK_OF_MOZILLA_VERSE_TEXT.value, timeout: timeout)
    }

    func assertExampleDomainPageDisplayed(timeout: TimeInterval = TIMEOUT) {
        XCTAssertTrue(exampleDomainTextExists(timeout: timeout), "The Example Domain page should be displayed")
    }

    func assertBookOfMozillaPageDisplayed(timeout: TimeInterval = TIMEOUT) {
        XCTAssertTrue(bookOfMozillaPageContentExists(timeout: timeout), "The Book of Mozilla page should be displayed")
    }

    /// Scoped to the web view: an app-wide text search is also satisfied by a homepage tile or a tab
    /// label carrying the same page title, which cannot tell which page is on screen.
    private func webViewShowsText(containing text: String, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let webViewText = app.webViews.staticTexts.containing(predicate).element(boundBy: 0)
        return BaseTestCase().mozWaitForElementToExist(webViewText, timeout: timeout, failOnTimeout: false)
    }

    func assertWebViewShowsText(containing text: String, timeout: TimeInterval = TIMEOUT) {
        XCTAssertTrue(webViewShowsText(containing: text, timeout: timeout), "The web page should show '\(text)'")
    }

    /// Waits for the ad test page's article text with its ad placements `hidden` or shown, then checks the
    /// state holds for a second, since turning on Block Ads reloads open tabs once its list is compiled.
    func assertAdPlacementsAre(hidden: Bool, timeout: TimeInterval = TIMEOUT_LONG) {
        let content = sel.webViewText(TestLabels.adPlacementsContent).element(in: app)
        let placements = TestLabels.adPlacements.map { sel.webViewText($0).element(in: app) }
        let pageInExpectedState = { content.exists && placements.allSatisfy { $0.exists != hidden } }

        let reachesState = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in pageInExpectedState() },
                                                     object: nil)
        let leavesState = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !pageInExpectedState() },
                                                    object: nil)
        leavesState.isInverted = true
        let settled = XCTWaiter().wait(for: [reachesState], timeout: timeout) == .completed
            && XCTWaiter().wait(for: [leavesState], timeout: 1) == .completed

        let visible = TestLabels.adPlacements.filter { sel.webViewText($0).element(in: app).exists }
        XCTAssertTrue(settled,
                      "Expected the ad placements to be \(hidden ? "hidden" : "shown"), page content shown: " +
                      "\(content.exists), visible placements: \(visible)")
    }

    /// The previous/next tab address bars only exist with a bottom toolbar. They sit off-screen
    /// and are never hittable, so only their existence can be checked.
    func assertTabSwipeIndicators(previous: Bool, next: Bool, timeout: TimeInterval = TIMEOUT) {
        let indicators = [(sel.ADDRESS_BAR_LEADING_SKELETON, previous), (sel.ADDRESS_BAR_TRAILING_SKELETON, next)]
        for (selector, shouldExist) in indicators {
            let indicator = selector.element(in: app)
            if shouldExist {
                BaseTestCase().mozWaitForElementToExist(indicator, timeout: timeout)
            } else {
                BaseTestCase().mozWaitForElementToNotExist(indicator, timeout: timeout)
            }
        }
    }

    func assertExampleDomainTextExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.STATIC_TEXT_EXAMPLE_DOMAIN.element(in: app), timeout: timeout)
    }

    func assertOpenDesignatedURLButtonExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(openDesignatedURLButton, timeout: timeout)
    }

    func tapOpenDesignatedURLButton() {
        openDesignatedURLButton.waitAndTap()
    }

    /// The button fades in with the address bar layout, and a tap sent before it settles is dropped
    /// with no hit point, so it is re-tapped until the field empties and the button goes away.
    func clearURL() {
        XCTAssertTrue(
            clearButton.tapUntilElementDisappears(clearButton),
            "The address bar was not cleared"
        )
    }

    func assertClearButtonExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(clearButton, timeout: timeout)
    }

    func assertClearButtonDoesNotExist(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToNotExist(clearButton, timeout: timeout)
    }

    func tapClearButtonIfExists() {
        clearButton.tapIfExists()
    }

    func assertFirefoxHomepageElementsCached() {
        let topSitesLinkID = "FirefoxHomepage.TopSites.itemCell"
        let youTubeLinkText = "YouTube"

        let topSitesLink = app.links[topSitesLinkID]
        let youTubeText = app.links.staticTexts[youTubeLinkText]

        BaseTestCase().mozWaitForElementToExist(topSitesLink)
        BaseTestCase().mozWaitForElementToExist(youTubeText)
    }

    func assertKeyboardFocusState(isFocusedOniPad: Bool) {
        var addressBar: XCUIElement { sel.ADDRESS_BAR.element(in: app) }
        if UIDevice.current.userInterfaceIdiom == .pad {
            let hasFocus = addressBar.value(forKey: "hasKeyboardFocus") as? Bool ?? false
            XCTAssertEqual(hasFocus, isFocusedOniPad, "The keyboard focus state on iPad is incorrect.")

            let keyboardCount = app.keyboards.count
                XCTAssertEqual(keyboardCount, 1, "The keyboard should be shown on iPad")
            } else {
                let hasFocus = addressBar.value(forKey: "hasKeyboardFocus") as? Bool ?? false
                XCTAssertEqual(hasFocus, false, "The keyboard focus state on iPhone should be false.")

                let keyboardCount = app.keyboards.count
                XCTAssertEqual(keyboardCount, 0, "The keyboard should not show on iPhone")
            }
    }

    func assertKeyboardBehaviorOnNewTab() {
        let addressBarElement = addressBar
        BaseTestCase().mozWaitForElementToExist(addressBarElement)

        XCTAssertFalse(addressBarElement.isSelected, "The URL should not have focus when tab is opened.")

        if UIDevice.current.userInterfaceIdiom == .pad {
            let keyboardVisible = app.keyboards.element.isVisible()
            XCTAssertTrue(keyboardVisible, "The keyboard should be shown on iPad for a new tab.")
        } else {
            let keyboardVisible = app.keyboards.element.isVisible()
            XCTAssertFalse(keyboardVisible, "The keyboard should not be shown on iPhone for a new tab.")
        }
    }

    func tapAddressBar() {
        addressBar.waitAndTap()
    }

    /// Drags the address bar onto `target`, holding it only one second so the tracking protection
    /// menu does not open and cover the drop target.
    func dragAddressBar(onto target: XCUIElement) {
        BaseTestCase().waitForElementsToExist([addressBar, target])
        let start = addressBar.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let end = target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 1, thenDragTo: end)
    }

    /// Drags the bottom address bar up to mid-screen, the release zone that opens the tab tray
    /// rather than closing the tab.
    func swipeUpOnAddressBar(timeout: TimeInterval = TIMEOUT) {
        addressBar.mozWaitElementHittable(timeout: timeout)
        let start = addressBar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    /// Taps the "<" chevron shown next to the address bar while it is being edited.
    func tapCancelEditButton() {
        cancelButton.waitAndTap()
    }

    /// Leaves address bar editing when the field holds keyboard focus, reporting whether it did.
    /// Probes with a short timeout so a run where editing is never active does not pay for it.
    @discardableResult
    func leaveAddressBarEditingIfActive(timeout: TimeInterval = TIMEOUT_PICKER_PROBE) -> Bool {
        guard addressBar.hasKeyboardFocus else { return false }
        cancelButton.tapIfExists(timeout: timeout)
        return addressBar.waitUntilKeyboardFocusLost(timeout: timeout)
    }

    /// Opening a blank new tab focuses the address bar, so the keyboard is raised on both idioms.
    func assertAddressBarFocusedWithKeyboard() {
        BaseTestCase().mozWaitForElementToExist(addressBar)
        XCTAssertTrue(addressBar.waitForKeyboardFocus(), "The address bar should have keyboard focus.")
        BaseTestCase().mozWaitForElementToExist(app.keyboards.element)
    }

    func assertAddressBarUnfocusedWithoutKeyboard() {
        BaseTestCase().mozWaitForElementToExist(addressBar)
        BaseTestCase().mozWaitForElementToNotExist(app.keyboards.element)
        XCTAssertFalse(addressBar.hasKeyboardFocus, "The address bar should not have keyboard focus.")
    }

    func dismissKeyboardIfVisible(maxTaps: Int = 3) {
        let keyboard = app.keyboards.firstMatch
        var remainingTaps = maxTaps

        BaseTestCase().mozWaitForElementToExist(cancelButton)

        while keyboard.exists && remainingTaps > 0 {
            cancelButton.waitAndTap()
            remainingTaps -= 1
        }
    }

    func assertURLAndKeyboardUnfocused(expectedURLValue: String) {
        let urlElement = addressBar

        BaseTestCase().mozWaitForValueContains(urlElement, value: expectedURLValue)

        XCTAssertFalse(urlElement.isSelected, "The URL should not have focus when custom page is loaded.")
        XCTAssertFalse(app.keyboards.element.isVisible(), "The keyboard is shown.")
    }

    func tapOnAddressBar() {
        let urlElement = addressBar
        urlElement.waitAndTap()
    }

    /// The address bar shows only the host until it is edited, so the full URL is read in edit mode.
    func assertLoadedURLStarts(with prefix: String, timeout: TimeInterval = TIMEOUT) {
        tapOnAddressBar()
        let startsWithPrefix = NSPredicate(format: "value BEGINSWITH %@", prefix)
        let expectation = XCTNSPredicateExpectation(predicate: startsWithPrefix, object: addressBar)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        let url = addressBar.value as? String ?? ""
        XCTAssertEqual(result, .completed, "The URL should start with '\(prefix)', but was '\(url)'")
        dismissURLBarOverlay()
    }

    // Pastes the clipboard contents into the address bar and asserts the resulting
    // value. Used to verify clipboard content in-app, avoiding the iOS 16+ cross-process paste prompt.
    func pasteAndAssertAddressBarContains(_ value: String) {
        let paste = sel.ADDRESS_BAR_EDIT_MENU_PASTE.element(in: app)
        if #available(iOS 27, *) {
            XCTAssertTrue(addressBar.tapUntilKeyboardFocused(), "The address bar did not receive keyboard focus")
            for _ in 0..<3 {
                if paste.mozWaitForElementToExist(timeout: TIMEOUT_PICKER_PROBE, failOnTimeout: false) {
                    break
                }
                addressBar.tap()
            }
        } else {
            if BaseTestCase().iPad() {
                addressBar.waitAndTap()
            } else {
                addressBar.press(forDuration: 1)
            }
            if !paste.exists {
                // A longer press can start a drag lift on iOS 15.
                if #available(iOS 16, *) {
                    addressBar.press(forDuration: 1)
                } else {
                    addressBar.press(forDuration: 0.8)
                }
            }
        }
        paste.waitAndTap()
        BaseTestCase().mozWaitForValueContains(addressBar, value: value)
    }

    func typeOnSearchBar(text: String) {
        addressBar.typeText(text)
    }

    func tapKeyboardGoButton() {
        sel.KEYBOARD_GO_BUTTON.element(in: app).waitAndTap()
    }

    /// Re-submits the address bar's current URL, which reloads the page.
    func submitAddressBar() {
        XCTAssertTrue(addressBar.tapUntilKeyboardFocused(), "The address bar never got keyboard focus")
        addressBar.typeText("\n")
    }

    /// Asserts the address bar sits in the top or the bottom half of the screen.
    func assertAddressBarPosition(atTop: Bool) {
        BaseTestCase().mozWaitForElementToExist(addressBar)
        let isInTopHalf = addressBar.frame.midY < app.frame.midY
        XCTAssertEqual(isInTopHalf, atTop, "The address bar should be at the \(atTop ? "top" : "bottom")")
    }

    func navigateToURL(_ url: String) {
        tapOnAddressBar()
        addressBar.typeText(url)
        addressBar.typeText("\r")
    }

    /// Unlike `navigateToURL`, clears the field first, so typing over a loaded page cannot append to its URL.
    func openURL(_ url: String) {
        tapOnAddressBar()
        typeURLIntoEmptiedAddressBar(url)
        addressBar.typeText("\r")
    }

    func typeOnWebFormTextField(_ text: String, submit: Bool = true) {
        let textField = webFormTextField()
        textField.waitAndTap()
        textField.typeText(submit ? "\(text)\r" : text)
    }

    // The web form's container identifier varies across iOS versions,
    // so look for the text field under either container.
    private func webFormTextField(containers: [String] = ["form", "body"]) -> XCUIElement {
        let candidates = containers.map { app.otherElements[$0].textFields.firstMatch }
        let deadline = Date().addingTimeInterval(TIMEOUT_LONG)
        while Date() < deadline {
            if let field = candidates.first(where: { $0.exists }) {
                return field
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return candidates.last ?? app.textFields.firstMatch
    }

    func assertCancelButtonOnUrlBarExists() {
        BaseTestCase().mozWaitForElementToExist(cancelButton)
    }

    func assertCancelButtonIsRightOfAddressBar() {
        BaseTestCase().waitForElementsToExist([addressBar, cancelButton])
        XCTAssertTrue(cancelButton.isRightOf(rightElement: addressBar),
                      "The Cancel button should be on the right side of the address bar")
    }

    func scrollPageDown() {
        let webView = app.webViews.firstMatch
        BaseTestCase().mozWaitForElementToExist(webView)
        webView.swipeUp()
        webView.swipeUp()
    }

    func scrollPageUp() {
        let webView = sel.WEB_VIEW.element(in: app)
        BaseTestCase().mozWaitForElementToExist(webView)
        webView.swipeDown()
        webView.swipeDown()
    }

    func assertPrivateBrowsingLabelExist() {
        let privateBrowsing = sel.PRIVATE_BROWSING.element(in: app)
        BaseTestCase().mozWaitForElementToExist(privateBrowsing)
    }

    func tapCancelButtonOnUrlBarExist() {
        cancelButton.waitAndTap()
    }

    func tapCancelButtonIfExist() {
        sel.CANCEL_BUTTON_URL_BAR.element(in: app).tapIfExists()
    }

    /// On iOS 16 the first Cancel tap right after a new tab opens is swallowed, leaving the keyboard up,
    /// which clips the lower homepage sections out of the accessibility tree.
    func dismissURLBarOverlay(maxAttempts: Int = 3) {
        for _ in 0..<maxAttempts {
            guard cancelButton.mozWaitForElementToExist(timeout: 5.0, failOnTimeout: false) else { return }
            cancelButton.tap()
            if BaseTestCase().mozWaitForElementToNotExist(cancelButton, timeout: 3.0, failOnTimeout: false) {
                return
            }
        }
        XCTFail("The URL bar is still in editing mode after \(maxAttempts) Cancel taps")
    }

    func assertReservedTLDNamesLinkExist(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.LINK_RESERVED_TLD_NAMES.element(in: app), timeout: timeout)
    }

    func addressToolbarContainValue(value: String) {
        BaseTestCase().mozWaitForValueContains(addressBar, value: value)
    }

    func tapOnBookOfMozilla() {
        bookText.waitAndTap()
    }

    func waitForBookOfMozillaToDisappear(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToNotExist(bookTextInTable, timeout: timeout)
    }

    func assertAddressBar_LockIconExist(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.ADDRESSTOOLBAR_LOCKICON.element(in: app))
    }

    func tapAddressBarLockIcon() {
        sel.ADDRESSTOOLBAR_LOCKICON.element(in: app).waitAndTap()
    }

    func assertAddressBar_LockIconOffExist(timeout: TimeInterval = TIMEOUT_LONG) {
        BaseTestCase().mozWaitForElementToExist(sel.ADDRESSTOOLBAR_LOCKICON_OFF.element(in: app))
    }

    func isAddressBarLockIconOffPresent() -> Bool {
        return sel.ADDRESSTOOLBAR_LOCKICON_OFF.element(in: app).exists
    }

    func assertAddressBarHasKeyboardFocus() {
        let addressBar = sel.ADDRESS_BAR.element(in: app)
        BaseTestCase().mozWaitForElementToExist(addressBar)

        let hasFocus = addressBar.value(forKey: "hasKeyboardFocus") as? Bool ?? false
        XCTAssertTrue(hasFocus, "Expected the address bar to have keyboard focus, but it doesn't.")
    }

    /// Asserts edit mode was fully left, not just that the keyboard went away: a dismissed keyboard
    /// with the address bar still focused (or the cancel button still up) leaves the toolbar in a
    /// state the user can't recover from by tapping the address bar again.
    func assertAddressBarLeftEditMode() {
        let addressBar = sel.ADDRESS_BAR.element(in: app)
        BaseTestCase().mozWaitForElementToExist(addressBar)
        BaseTestCase().mozWaitForElementToNotExist(app.keyboards.firstMatch)
        BaseTestCase().mozWaitForElementToNotExist(cancelButton)

        let hasFocus = addressBar.value(forKey: "hasKeyboardFocus") as? Bool ?? false
        XCTAssertFalse(hasFocus, "Expected the address bar to have left edit mode, but it still has focus.")
    }

    /// Re-focuses the address bar and asserts the keyboard comes back. Pairs with
    /// `assertAddressBarLeftEditMode()`: together they catch a toolbar that looks dismissed but no
    /// longer responds to taps.
    func assertAddressBarRegainsKeyboardFocus() {
        tapOnAddressBar()
        assertAddressBarHasKeyboardFocus()
        BaseTestCase().mozWaitForElementToExist(app.keyboards.firstMatch)
    }

    // MARK: - Address bar long press menu

    /// Long presses the address bar to reveal Firefox's own context menu (Paste & Go / Paste /
    /// Copy Address). Retries once: the first press can land before the toolbar settles.
    func longPressAddressBar(duration: TimeInterval = 1.0) {
        let contextMenu = sel.ADDRESS_BAR_CONTEXT_MENU.element(in: app)
        BaseTestCase().mozWaitForElementToExist(addressBar)
        addressBar.press(forDuration: duration)
        guard !contextMenu.mozWaitForElementToExist(timeout: TIMEOUT, failOnTimeout: false) else { return }
        addressBar.press(forDuration: duration)
        BaseTestCase().mozWaitForElementToExist(contextMenu)
    }

    /// `Paste & Go` and `Paste` are only built when the pasteboard holds a string, and
    /// `Copy Address` only when the selected tab has a display URL, so seed both before asserting.
    func assertAddressBarContextMenuOptionsExist() {
        BaseTestCase().waitForElementsToExist([
            sel.ADDRESS_BAR_CONTEXT_MENU.element(in: app),
            sel.CONTEXT_MENU_PASTE_AND_GO.element(in: app),
            sel.CONTEXT_MENU_PASTE.element(in: app),
            sel.CONTEXT_MENU_COPY_ADDRESS.element(in: app)
        ])
    }

    func tapContextMenuCopyAddress() {
        sel.CONTEXT_MENU_COPY_ADDRESS.element(in: app).waitAndTap()
        BaseTestCase().mozWaitForElementToNotExist(sel.ADDRESS_BAR_CONTEXT_MENU.element(in: app))
    }

    func dismissAddressBarContextMenu() {
        app.webViews["contentView"].waitAndTap()
        BaseTestCase().mozWaitForElementToNotExist(sel.ADDRESS_BAR_CONTEXT_MENU.element(in: app))
    }

    // MARK: - Web page text selection menu

    /// iOS 27 merges inline words into paragraph labels. Press the supplied offset in the matching
    /// paragraph on iOS 27, or the standalone word's accessibility element on earlier versions.
    func longPressWebPageWord(_ earlierIOSWord: String,
                              inTextContaining iOS27Paragraph: String,
                              at iOS27Offset: CGPoint,
                              duration: TimeInterval = 3.0) {
        if #available(iOS 27, *) {
            let element = sel.webPageTextContaining(iOS27Paragraph).element(in: app)
            BaseTestCase().mozWaitForElementToExist(element)
            element.pressAtPoint(iOS27Offset, forDuration: duration)
        } else {
            let element = sel.webViewText(earlierIOSWord).element(in: app)
            BaseTestCase().mozWaitForElementToExist(element)
            element.press(forDuration: duration)
        }
    }

    /// Taps the page to clear a text selection left from a previous long press.
    func tapToClearTextSelection() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
    }

    func assertTextSelectionMenuShown(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sel.TEXT_SELECTION_MENU_COPY.element(in: app), timeout: timeout)
    }

    /// The production app shows the VPN onboarding sheet over the browser, which takes the keyboard focus.
    func dismissVPNOnboardingSheetIfPresent() {
        let closeButton = sel.VPN_ONBOARDING_CLOSE_BUTTON.element(in: app)
        if closeButton.mozWaitForElementToExist(timeout: 3, failOnTimeout: false) {
            closeButton.tap()
            BaseTestCase().mozWaitForElementToNotExist(closeButton)
        }
    }

    func copyAddressBarText() {
        let selectAll = sel.TEXT_SELECTION_MENU_SELECT_ALL.element(in: app)
        let isPad = BaseTestCase().iPad()
        if isPad { addressBar.waitAndTap() }
        for _ in 0..<2 {
            if isPad {
                addressBar.waitAndTap()
            } else {
                addressBar.press(forDuration: 1)
            }
            if selectAll.mozWaitForElementToExist(timeout: 3, failOnTimeout: false) { break }
        }
        selectAll.waitAndTap()
        tapTextSelectionMenuCopy()
    }

    func tapTextSelectionMenuCopy() {
        tapTextSelectionMenuItem(sel.TEXT_SELECTION_MENU_COPY)
    }

    func tapTextSelectionMenuShare() {
        tapTextSelectionMenuItem(sel.TEXT_SELECTION_MENU_SHARE)
    }

    func tapTextSelectionMenuSearchWithFirefox() {
        tapTextSelectionMenuItem(sel.TEXT_SELECTION_MENU_SEARCH_WITH_FIREFOX)
    }

    func tapTextSelectionMenuFindInPage() {
        tapTextSelectionMenuItem(sel.TEXT_SELECTION_MENU_FIND_IN_PAGE)
    }

    /// The edit menu only fits a few items, so page forward until the item is shown.
    private func tapTextSelectionMenuItem(_ selector: Selector, maxPages: Int = 4) {
        let item = selector.element(in: app)
        let more = sel.TEXT_SELECTION_MENU_MORE.element(in: app)
        for _ in 0..<maxPages where !item.mozWaitForElementToExist(timeout: TIMEOUT_PICKER_PROBE, failOnTimeout: false) {
            more.waitAndTap()
        }
        item.waitAndTap()
    }

    func longPressLink(named linkName: String, duration: TimeInterval = 2.0) {
        let link = sel.linkElement(named: linkName).element(in: app)
        BaseTestCase().mozWaitForElementToExist(link)
        link.press(forDuration: duration)
    }

    func waitForLinkPreview(named preview: String) {
        // iOS wraps URL preview labels with LRI/PDI bidi isolates.
        let isolated = "\u{2066}\(preview)\u{2069}"
        let previewLabel = sel.linkPreview(named: isolated).element(in: app)
        BaseTestCase().mozWaitForElementToExist(previewLabel)
    }

    func longPressFirstLink() {
        let firstLink = app.webViews.links.firstMatch
        BaseTestCase().mozWaitForElementToExist(firstLink)
        firstLink.press(forDuration: 1)
    }

    func assertTypeSuggestText(text: String) {
        let suggestedText = app.tables.firstMatch.cells.staticTexts[text]
        BaseTestCase().mozWaitForElementToExist(suggestedText)
    }

    func assertNumberOfSuggestedLines(expectedLines: Int) {
        let suggestedLines = app.tables.firstMatch.cells
        XCTAssertEqual(suggestedLines.count, expectedLines)
    }

    func assertAddressBarExists(duration: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(addressBar, timeout: duration)
    }

    func getAddressBarElement() -> XCUIElement {
        BaseTestCase().mozWaitForElementToExist(addressBar)
        return addressBar
    }

    func tapCancelButtonOnUrlWithRetry() {
        cancelButton.tapWithRetry()
    }

    func assertWebPageText(with text: String) {
        let text = sel.webPageElement(with: text).element(in: app)
        BaseTestCase().mozWaitForElementToExist(text)
    }

    func assertWebPageTextDoesNotExist(with text: String) {
        let text = sel.webPageElement(with: text).element(in: app)
        BaseTestCase().mozWaitForElementToNotExist(text)
    }

    func tapWebViewTextIfExists(text: String) {
        app.webViews.staticTexts[text].tapIfExists()
    }

    func dismissMicrosurveyIfExists() {
        let microsurveyCloseButton = sel.MICROSURVEY_CLOSE_BUTTON.element(in: app)
        microsurveyCloseButton.tapIfExists()
    }

    func assertWebViewLoaded(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(app.webViews.firstMatch, timeout: timeout)
    }

    func assertWebViewHasContent(timeout: TimeInterval = TIMEOUT) {
        let firstText = app.webViews.firstMatch.staticTexts.firstMatch
        BaseTestCase().mozWaitForElementToExist(firstText, timeout: timeout)
    }

    func tapWebViewButton(buttonText: String) {
        app.webViews.buttons[buttonText].waitAndTap()
    }

    private func assertWebElements(
        shouldExist: Bool = true,
        _ elements: XCUIElement...,
        timeout: TimeInterval = TIMEOUT_LONG
    ) {
        let base = BaseTestCase()
        for element in elements {
            if shouldExist {
                base.mozWaitForElementToExist(element, timeout: timeout)
            } else {
                base.mozWaitForElementToNotExist(element, timeout: timeout)
            }
        }
    }

    /// An element in the web view, matched by its type and its label, identifier or placeholder.
    typealias WebViewElement = (type: XCUIElement.ElementType, label: String)

    func assertWebViewElements(
        _ elements: [WebViewElement],
        shouldExist: Bool = true,
        timeout: TimeInterval = TIMEOUT_LONG
    ) {
        for (type, label) in elements {
            let element = sel.webViewElement(type, labeled: label).element(in: app)
            assertWebElements(shouldExist: shouldExist, element, timeout: timeout)
        }
    }

    func assertWebViewImageExists(timeout: TimeInterval = TIMEOUT_LONG) {
        assertWebElements(sel.WEB_VIEW_IMAGE.element(in: app), timeout: timeout)
    }

    /// Non-failing wait for the progress indicator to disappear; returns whether it did within `timeout`.
    func pageFinishesLoading(within timeout: TimeInterval) -> Bool {
        sel.PROGRESS_INDICATOR.element(in: app).mozWaitForElementToNotExist(timeout: timeout, failOnTimeout: false)
    }

    enum SuggestKind {
        case sponsored
        case nonSponsored
    }

    /// Suggest titles come from remote data that can change at any time, so they are matched on a
    /// stable prefix (e.g. "Wikipedia - FIFA") rather than the full title.
    /// - Parameter kind: only `.sponsored` asserts the "Sponsored" label, which is not scoped to the
    /// row, so its absence cannot be asserted without tripping on other sponsored entries.
    /// - Parameter suggestSectionExists: defaults to `shouldExist`; pass `true` when only one kind of
    /// entry is filtered out and the section itself stays.
    func assertSuggestResult(
        titlePrefix: String,
        kind: SuggestKind,
        shouldExist: Bool = true,
        suggestSectionExists: Bool? = nil,
        timeout: TimeInterval = TIMEOUT_LONG
    ) {
        assertWebElements(
            shouldExist: suggestSectionExists ?? shouldExist,
            sel.SEARCH_SETTINGS_BUTTON.element(in: app),
            timeout: timeout
        )
        assertWebElements(
            shouldExist: shouldExist,
            sel.suggestResultTitle(beginningWith: titlePrefix).element(in: app),
            timeout: timeout
        )

        guard kind == .sponsored else { return }
        assertWebElements(shouldExist: shouldExist, sel.SPONSORED_LABEL.element(in: app), timeout: timeout)
    }

    /// Searches for `term` and asserts a Firefox Suggest entry whose title starts with `titlePrefix` is
    /// offered. A suggest query interrupted while the term is still being typed is dropped silently,
    /// hence the retyping.
    func searchAndAssertSuggestResult(term: String, titlePrefix: String, kind: SuggestKind, maxAttempts: Int = 3) {
        let title = sel.suggestResultTitle(beginningWith: titlePrefix).element(in: app)
        for _ in 0..<maxAttempts {
            searchFromAddressBar(term: term)
            if title.mozWaitForElementToExist(timeout: 5, failOnTimeout: false) { break }
        }
        assertSuggestResult(titlePrefix: titlePrefix, kind: kind)
    }

    /// Asserts the non-sponsored row whose title starts with `titlePrefix` directly follows the Firefox
    /// Suggest header, which holds a single entry, and has no "Sponsored" description.
    func assertNonSponsoredSuggestRowUI(titlePrefix: String, timeout: TimeInterval = TIMEOUT) {
        let header = sel.FIREFOX_SUGGEST_HEADER.element(in: app)
        let title = sel.suggestResultTitle(beginningWith: titlePrefix).element(in: app)
        let row = sel.suggestResultRow(titleBeginningWith: titlePrefix).element(in: app)
        assertWebElements(header, row, title)

        // Search engine suggestions arriving late shift the table, so poll until the layout settles
        let isDirectlyBelowHeader = NSPredicate { _, _ in abs(row.frame.minY - header.frame.maxY) <= 1 }
        let expectation = XCTNSPredicateExpectation(predicate: isDirectlyBelowHeader, object: nil)
        XCTAssertEqual(
            XCTWaiter().wait(for: [expectation], timeout: timeout),
            .completed,
            "The suggestion is not the row directly under the Firefox Suggest header"
        )
        assertWebElements(shouldExist: false, row.staticTexts[sel.SPONSORED_LABEL.value])
    }

    func assertFirefoxSuggestHeader(shouldExist: Bool = true, timeout: TimeInterval = TIMEOUT_LONG) {
        assertWebElements(shouldExist: shouldExist, sel.FIREFOX_SUGGEST_HEADER.element(in: app), timeout: timeout)
    }

    /// Asserts on an address bar row backed by local data (browsing history or bookmarks), which is
    /// listed by page title rather than under the Firefox Suggest section.
    func assertSuggestionRow(titled title: String, shouldExist: Bool = true, timeout: TimeInterval = TIMEOUT_LONG) {
        assertWebElements(
            shouldExist: shouldExist,
            sel.suggestionRow(titled: title).element(in: app),
            timeout: timeout
        )
    }

    /// A late toolbar state update can reset the field right after the first keystroke ("ifa" for
    /// "fifa"), so the term is cleared and retyped until the address bar starts with it.
    func searchFromAddressBar(term: String, maxAttempts: Int = 3) {
        let hasTerm = NSPredicate(format: "value BEGINSWITH %@", term)
        for _ in 0..<maxAttempts {
            addressBar.tapUntilKeyboardFocused()
            clearAddressBarText()
            typeOnSearchBar(text: term)
            let expectation = XCTNSPredicateExpectation(predicate: hasTerm, object: addressBar)
            if XCTWaiter().wait(for: [expectation], timeout: TIMEOUT_PICKER_PROBE) == .completed { return }
        }
    }

    /// Like `openURL`, but retypes the URL until the field holds all of it, since a new tab can drop the
    /// first keystroke and turn "http://host" into a lookup of the host "ttp".
    func openTypedURL(_ url: String) {
        searchFromAddressBar(term: url)
        assertAddressBarValueEquals(url, timeout: TIMEOUT_PICKER_PROBE)
        typeOnSearchBar(text: "\r")
    }

    /// Empties the address bar, then types `url` and checks it. If the field was not emptied or a keystroke
    /// was swallowed, it is emptied again and the URL retyped.
    private func typeURLIntoEmptiedAddressBar(_ url: String) {
        clearAddressBarText()
        guard addressBar.tapUntilKeyboardFocused() else { return }
        addressBar.typeTextVerified(url) { [self] in
            clearAddressBarText()
            addressBar.tapUntilKeyboardFocused()
        }
    }

    /// Fails rather than returning with text still in the field, so a retry cannot append to the
    /// previous term and search for "amazonamazon" instead.
    private func clearAddressBarText() {
        guard clearButton.mozWaitForElementToExist(timeout: TIMEOUT_PICKER_PROBE, failOnTimeout: false) else { return }
        clearButton.waitAndTap()
        XCTAssertTrue(
            clearButton.waitUntilGone(),
            "The address bar still holds text after tapping the clear button"
        )
    }

    func assertSuggestedLinesNotEmpty() {
        let suggestedLines = app.tables.firstMatch.cells
        XCTAssertNotEqual(suggestedLines.count, 0, "Expected suggestions to appear")
    }

    func tapSaveButtonIfExist() {
        let saveButton = sel.SAVE_BUTTON.element(in: app)
        saveButton.tapIfExists()
    }

    func swipeToAndValidateAddressBarValue(swipeRight: Bool,
                                           _ value: String,
                                           durations: [TimeInterval] = [0.06, 0.02],
                                           maxAttempts: Int = 2,
                                           checkTimeout: TimeInterval = 2.0) {
        // Ensure address bar exists and is hittable
        BaseTestCase().mozWaitForElementToExist(addressBar)
        let waitUntil = Date().addingTimeInterval(2)
        while !addressBar.isHittable && Date() < waitUntil {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        guard addressBar.isHittable else {
            XCTFail("Address bar not hittable, cannot perform swipe")
            return
        }

        // Coordinates with margins to avoid edge gestures
        let leftPoint = addressBar.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5))
        let rightPoint = addressBar.coordinate(withNormalizedOffset: CGVector(dx: 2, dy: 0.5))
        let startPoint = swipeRight ? leftPoint : rightPoint
        let endPoint = swipeRight ? rightPoint : leftPoint

        for attempt in 0..<maxAttempts {
            let duration = durations[min(attempt, durations.count - 1)]
            // Press-and-drag; varying `duration` changes the feel/velocity of the gesture
            startPoint.press(forDuration: duration, thenDragTo: endPoint)

            // Let UI settle briefly
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))

            // Poll address bar value for the expected substring
            let deadline = Date().addingTimeInterval(checkTimeout)
            var success = false
            while Date() < deadline {
                if let val = (addressBar.value as? String), val.contains(value) {
                    success = true
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            }
            assertAddressBarContains(value: value)
            if success { return }
        }

        XCTFail("Failed to achieve expected address bar value '\(value)' after \(maxAttempts) attempts")
    }

    func waitForClipboardToastToDisappear(timeout: TimeInterval = TIMEOUT) {
        let clipboardToast = sel.CLIPBOARD_TOAST.element(in: app)
        BaseTestCase().mozWaitForElementToNotExist(clipboardToast, timeout: timeout)
    }

    func bookmarkSavedToastExists(timeout: TimeInterval = TIMEOUT) -> Bool {
        let bookmarkToast = sel.BOOKMARK_SAVED_TOAST.element(in: app)
        return BaseTestCase().mozWaitForElementToExist(bookmarkToast, timeout: timeout, failOnTimeout: false)
    }

    func assertLinkExists(named name: String, timeout: TimeInterval = TIMEOUT) {
        let link = app.links[name].firstMatch
        BaseTestCase().mozWaitForElementToExist(link, timeout: timeout)
    }

    func tapLink(named name: String) {
        let link = Selector.linkByLabel(name, description: "'\(name)' link in the web page", groups: ["browser"])
        link.element(in: app).waitAndTap()
    }

    func assertWebViewLinkTextExists(text: String, timeout: TimeInterval = TIMEOUT) {
        let linkText = app.webViews.links.staticTexts[text]
        BaseTestCase().mozWaitForElementToExist(linkText, timeout: timeout)
    }

    /// - Parameter verifyingCopy: also asserts the title and body text, which the presence of the
    /// labels alone does not cover: an empty or wrong message still satisfies the identifiers.
    func assertPrivateModeMessageCardExists(verifyingCopy: Bool = false, timeout: TimeInterval = TIMEOUT) {
        let title = sel.PRIVATE_MODE_HOMEPAGE_TITLE.element(in: app)
        BaseTestCase().mozWaitForElementToExist(title, timeout: timeout)
        guard verifyingCopy else { return }

        let body = sel.PRIVATE_MODE_HOMEPAGE_BODY.element(in: app)
        BaseTestCase().mozWaitForElementToExist(body, timeout: timeout)
        XCTAssertEqual(title.label, sel.PRIVATE_MODE_HOMEPAGE_TITLE_TEXT_EN, "Private homepage title copy changed")
        XCTAssertEqual(body.label, sel.PRIVATE_MODE_HOMEPAGE_BODY_TEXT_EN, "Private homepage body copy changed")
    }

    func tapPrivateModeActivityLink() {
        sel.PRIVATE_MODE_HOMEPAGE_LINK.element(in: app).waitAndTap()
    }

    /// Taps Login on the cookie test page, which stores its login cookies, and waits for LOGGED_IN.
    func logInOnCookiePage() {
        let webview = app.webViews.firstMatch
        webview.buttons["Login"].waitAndTap()
        assertCookiePageLoggedIn()
    }

    func assertCookiePageLoggedIn() {
        BaseTestCase().mozWaitForElementToExist(sel.COOKIE_STATUS_LOGGED_IN.element(in: app))
    }

    func assertCookiePageLoggedOut() {
        BaseTestCase().mozWaitForElementToExist(sel.COOKIE_STATUS_LOGGED_OUT.element(in: app))
    }

    func assertCookiePageLoaded() {
        let webview = app.webViews.firstMatch
        BaseTestCase().mozWaitForElementToExist(webview.staticTexts["Cookie Test Page"])
        BaseTestCase().mozWaitForElementToExist(webview.textFields.firstMatch)
        BaseTestCase().mozWaitForElementToExist(webview.buttons["Login"])
        BaseTestCase().mozWaitForElementToExist(webview.buttons["Logout"])
    }
 }
