// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

let testBasicHTTPAuthURL = "https://httpbin.org/basic-auth/guest/guest"

class AuthenticationTest: BaseTestCase {
    private var browserScreen: BrowserScreen!
    private var toolbarScreen: ToolbarScreen!
    private var httpAuthenticationScreen: HTTPAuthenticationScreen!
    private var springboardScreen: SpringboardScreen!

    let guestCredential = "guest"

    override func setUp() async throws {
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        httpAuthenticationScreen = HTTPAuthenticationScreen(app: app)
        springboardScreen = SpringboardScreen()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2360560
    // Regression
    func testBasicHTTPAuthenticationPromptVisibleAndLogin() {
        browserScreen.openURL(testBasicHTTPAuthURL)
        waitUntilPageLoad()

        // Wait for the element to appear within the timeout
        if !httpAuthenticationScreen.isPromptDisplayed(timeout: 5) {
            // User already logged, tap on reload button
            toolbarScreen.tapReloadButton()
            waitUntilPageLoad()
        }
        httpAuthenticationScreen.assertPromptDisplayed(host: "httpbin.org", realm: "Fake Realm")
        httpAuthenticationScreen.logIn(username: guestCredential, password: guestCredential)
        waitUntilPageLoad()
        springboardScreen.dismissSavePasswordPromptIfPresent()
        /* There is no other way to verify basic auth is successful as the webview is
         inaccessible after sign in to verify the success text. */
        httpAuthenticationScreen.assertPromptDismissed()
        // Added this check to ensure the BasicAuth login is persisting after app restart as well.
        forceRestartApp()
        browserScreen.openURL(testBasicHTTPAuthURL)
        waitUntilPageLoad()
        if httpAuthenticationScreen.isLogInButtonDisplayed() {
            httpAuthenticationScreen.logIn(username: guestCredential, password: guestCredential)
            waitUntilPageLoad()
        }
        httpAuthenticationScreen.assertAuthenticatedResponse()
    }
}
