// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class HTTPAuthenticationScreen {
    private let app: XCUIApplication
    private let sel: HTTPAuthenticationSelectorsSet

    init(app: XCUIApplication, selectors: HTTPAuthenticationSelectorsSet = HTTPAuthenticationSelectors()) {
        self.app = app
        self.sel = selectors
    }

    private var cancelButton: XCUIElement { sel.CANCEL_BUTTON.element(in: app) }
    private var logInButton: XCUIElement { sel.LOG_IN_BUTTON.element(in: app) }

    func isPromptDisplayed(timeout: TimeInterval = TIMEOUT) -> Bool {
        sel.ALERT_TITLE.element(in: app).mozWaitForElementToExist(timeout: timeout, failOnTimeout: false)
    }

    func isLogInButtonDisplayed() -> Bool {
        logInButton.exists
    }

    /// Asserts the prompt shows the site's realm, the field placeholders and both buttons.
    func assertPromptDisplayed(host: String, realm: String) {
        BaseTestCase().mozWaitForElementToExist(sel.realmMessage(host: host, realm: realm).element(in: app))
        BaseTestCase().mozWaitForValueContains(
            sel.USERNAME_FIELD.element(in: app),
            value: String.AuthenticatorUsernamePlaceholder
        )
        BaseTestCase().mozWaitForValueContains(
            sel.PASSWORD_FIELD.element(in: app),
            value: String.AuthenticatorPasswordPlaceholder
        )
        BaseTestCase().waitForElementsToExist([cancelButton, logInButton])
    }

    func assertPromptDismissed(timeout: TimeInterval = 5) {
        BaseTestCase().mozWaitForElementToNotExist(cancelButton, timeout: timeout)
        BaseTestCase().mozWaitForElementToNotExist(logInButton, timeout: timeout)
    }

    func logIn(username: String, password: String) {
        sel.USERNAME_FIELD.element(in: app).typeText(username)
        sel.PASSWORD_FIELD.element(in: app).tapAndTypeText(password)
        // On iOS 27 the alert is still sliding up to clear the keyboard when its buttons first appear, so a tap
        // right away lands where "Log in" used to be. Wait for the alert to settle and retry if it stays.
        let alert = app.alerts.firstMatch
        for _ in 0..<3 {
            alert.waitForFrameToSettle()
            logInButton.waitUntilHittable()
            logInButton.tap()
            if alert.waitUntilGone(timeout: 3) { break }
        }
    }

    func assertAuthenticatedResponse() {
        BaseTestCase().mozWaitForElementToExist(sel.AUTHENTICATED_RESPONSE.element(in: app))
    }
}
