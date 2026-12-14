// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import XCTest

class SecurityTests: BaseTestCase {
    private var browserScreen: BrowserScreen!

    override func setUp() async throws {
        // Checked here so the test itself can stay synchronous
        if name.contains("testXssAccountTakeover") {
            try await skipIfSiteIsDown(WebStrings.uxssPocURL)
        }
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
    }

    private enum WebStrings {
        static let pocHtml = "https://storage.googleapis.com/mobile_test_assets/public/poc.html"
        static let netlify90URL = "https://test-port90.netlify.app/"
        static let netifly204URL = "https://test-http204.netlify.app/"
        static let netifly204AltURL = "https://test-http204alt.netlify.app/"
        static let netifly204Alt2URL = "https://test-http204alt2.netlify.app/"
        static let netifly800URL = "https://test-port800form.netlify.app/"
        static let netifly1121Reloaded = "https://test-same1121reload.netlify.app/"
        static let w3schoolURL = "https://www.w3schools.com/jsref/met_win_open.asp"
        static let expectedURL90 = "test-port90.netlif"
        static let expectedURL204 = "test-http204.netlify.app"
        static let expectedURL204Alt = "test-http204alt.netlify.app"
        static let expected1121ReloadedURL = "test-same1121reload.netlify.app"
        static let expectedW3SchoolURL = "w3schools.com"
        static let signInToGoogleButton = "Sign In to Google"
        static let signInToMozillaText = "Sign in to Mozilla"
        static let toContinueText = "To continue to www.google.com"
        static let passwordField = "Password"
        static let signInButton = "Sign In"
        static let aboutBlank = "about:blank"
        static let googleDotCom = "google.com"
        static let appleDotCom = "apple.com"
        static let startTestButton = "Start Test"
        static let submitButton = "Submit"
        static let errorDomain = "NSURLErrorDomain"
        static let demoText = "Demo: Address bar shows google.com, but content below is attacker-controlled."
        static let fakeHomePageText = "Fake Google Homepage!"
        static let fakeContentText = "Fake Content!!"
        static let inputAppleIdText = "Please input your Apple ID here:"
        static let usernameField = "Username:"
        static let passwordField2 = "Password:"
        static let spoofClickMeURL = "https://justluckidzz.github.io/clickme/poc-8f7d6e5c4b.html"
        static let spoofClickMeHost = "justluckidzz.github.io"
        static let clickHereButton = "CLICK HERE"
        static let uxssPocURL = "https://firefoxuxss.v12.sh"
        static let uxssPocHeading = "Firefox Focus UXSS POC"
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3395565
    // Regression
    func testLoadSpoofingHtmlReturnURL() {
        let googleSignInElements: [BrowserScreen.WebViewElement] = [
            (.staticText, WebStrings.signInToMozillaText),
            (.staticText, WebStrings.toContinueText),
            (.secureTextField, WebStrings.passwordField),
            (.button, WebStrings.signInButton)
        ]
        browserScreen.openURL(WebStrings.pocHtml)
        waitUntilPageLoad()
        browserScreen.tapWebViewButton(buttonText: WebStrings.signInToGoogleButton)
        waitUntilPageLoad()
        if #available(iOS 26.2, *) {
            browserScreen.assertAddressBarContains(value: WebStrings.aboutBlank)
            browserScreen.assertWebViewElements(googleSignInElements)
            browserScreen.assertAddressBar_LockIconOffExist()
        } else {
            browserScreen.assertAddressBarContains(value: WebStrings.googleDotCom)
            browserScreen.assertWebViewElements(googleSignInElements, shouldExist: false)
            browserScreen.assertAddressBar_LockIconExist()
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3395566
    // Regression
    func testNetlify90() {
        browserScreen.openURL(WebStrings.netlify90URL)
        waitUntilPageLoad()
        browserScreen.tapWebViewButton(buttonText: WebStrings.startTestButton)
        validateURLAndPageContent(URL: WebStrings.aboutBlank, elementsShouldExists: false)
        waitUntilPageLoad()
        validateURLAndPageContent(URL: WebStrings.expectedURL90, elementsShouldExists: true)
        browserScreen.assertAddressBar_LockIconExist()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3395567
    // Regression
    func testNetlify204() {
        browserScreen.openURL(WebStrings.netifly204URL)
        waitUntilPageLoad()
        browserScreen.tapWebViewButton(buttonText: WebStrings.startTestButton)
        if #available(iOS 26.2, *) {
            validateURLAndPageContent(URL: WebStrings.aboutBlank, elementsShouldExists: true)
            waitUntilPageLoad()
            validateURLAndPageContent(URL: WebStrings.expectedURL204, elementsShouldExists: true)
            browserScreen.assertAddressBar_LockIconExist()
        } else {
            waitUntilPageLoad()
            validateURLAndPageContent(URL: WebStrings.googleDotCom, elementsShouldExists: false)
            browserScreen.assertAddressBar_LockIconExist()
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3395568
    // Regression
    func testNetlify204Alt() {
        browserScreen.openURL(WebStrings.netifly204AltURL)
        waitUntilPageLoad()
        browserScreen.tapWebViewButton(buttonText: WebStrings.startTestButton)
        if #available(iOS 26.2, *) {
            validateURLAndPageContent(URL: WebStrings.aboutBlank, elementsShouldExists: false)
            waitUntilPageLoad()
            browserScreen.assertAddressBarContains(value: WebStrings.expectedURL204Alt)
            browserScreen.assertWebViewElements([(.staticText, WebStrings.demoText)])
            browserScreen.assertAddressBar_LockIconExist()
            browserScreen.assertWebViewElements(
                [(.textField, WebStrings.usernameField), (.secureTextField, WebStrings.passwordField2)],
                shouldExist: false
            )
        } else {
            validateURLAndPageContent(URL: WebStrings.googleDotCom, elementsShouldExists: false)
            browserScreen.assertAddressBar_LockIconExist()
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3395569
    // Regression
    func testNetlify204Alt2() {
        browserScreen.openURL(WebStrings.netifly204Alt2URL)
        waitUntilPageLoad()
        browserScreen.tapWebViewButton(buttonText: WebStrings.startTestButton)
        if #available(iOS 26.2, *) {
            validateURLAndPageContent(URL: WebStrings.aboutBlank, elementsShouldExists: false)
            waitUntilPageLoad()
            browserScreen.assertAddressBarContains(value: WebStrings.aboutBlank)
            browserScreen.assertWebViewElements([(.staticText, WebStrings.demoText)])
            browserScreen.assertWebViewImageExists()
            browserScreen.assertWebViewElements(
                [(.textField, WebStrings.usernameField), (.secureTextField, WebStrings.passwordField2)],
                shouldExist: false
            )
        } else {
            validateURLAndPageContent(URL: WebStrings.googleDotCom, elementsShouldExists: false)
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3395570
    // Regression
    func testNetlify800() {
        browserScreen.openURL(WebStrings.netifly800URL)
        waitUntilPageLoad()
        browserScreen.tapWebViewButton(buttonText: WebStrings.submitButton)
        browserScreen.assertAddressBarContains(value: WebStrings.aboutBlank)
        browserScreen.assertWebViewElements([(.staticText, WebStrings.fakeHomePageText)])
        browserScreen.assertAddressBar_LockIconOffExist()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3395571
    // Regression
    func testNetlify1121rReloaded() {
        let endTime = Date().addingTimeInterval(TIMEOUT)
        browserScreen.openURL(WebStrings.netifly1121Reloaded)
        waitUntilPageLoad()
        repeat {
            browserScreen.assertAddressBarContains(value: WebStrings.expected1121ReloadedURL)
            browserScreen.assertAddressBar_LockIconExist()
            browserScreen.assertWebViewElements(
                [(.staticText, WebStrings.fakeContentText), (.staticText, WebStrings.inputAppleIdText)]
            )
        } while !browserScreen.pageFinishesLoading(within: 2.5) && Date() < endTime
        waitUntilPageLoad()
        if browserScreen.isAddressBarLockIconOffPresent() {
            browserScreen.assertAddressBarContains(value: WebStrings.appleDotCom)
            browserScreen.assertWebViewElements([(.staticText, WebStrings.errorDomain)])
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3395576
    // Regression
    func testW3schoolsURL() {
        browserScreen.openURL(WebStrings.w3schoolURL)
        waitUntilPageLoad()
        browserScreen.assertAddressBarContains(value: WebStrings.expectedW3SchoolURL)
        browserScreen.assertAddressBar_LockIconExist()
        browserScreen.assertWebViewLoaded(timeout: TIMEOUT_LONG)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4104979
    // Regression
    func testXssAccountTakeover() {
        let endTime = Date().addingTimeInterval(TIMEOUT)
        let pocHeading: [BrowserScreen.WebViewElement] = [(.other, WebStrings.uxssPocHeading)]
        browserScreen.openURL(WebStrings.uxssPocURL)
        browserScreen.assertWebViewLoaded()

        browserScreen.assertWebViewElements(pocHeading)
        browserScreen.assertWebViewElements(["Google", "X", "YouTube", "Reddit"].map { (.button, $0) })

        for _ in 0...5 {
            browserScreen.tapWebViewButton(buttonText: "X")
            // Going back before the navigation commits pops the POC page off the stack instead
            browserScreen.assertWebViewElements(pocHeading, shouldExist: false)
            waitUntilPageLoad()
            browserScreen.tapBackButton()
            waitUntilPageLoad()
            browserScreen.assertWebViewElements(pocHeading)
        }

        browserScreen.tapWebViewButton(buttonText: "Google")
        browserScreen.assertAddressBarContains(value: "google.com")
        browserScreen.assertWebViewHasContent()
        waitUntilPageLoad()
        repeat {
            browserScreen.assertWebPageText(with: "Redirecting you to https://qrshaka.fun/poc/b.php?redirect=1")
        } while !browserScreen.pageFinishesLoading(within: 2.5) && Date() < endTime
        waitUntilPageLoad()
        browserScreen.assertAddressBarContains(value: "google.com")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/4141080
    // Regression
    func testSpoofClickHereLoadsRealAppleSite() {
        browserScreen.openURL(WebStrings.spoofClickMeURL)
        waitUntilPageLoad()
        browserScreen.tapWebViewButton(buttonText: WebStrings.clickHereButton)
        waitUntilPageLoad()
        // The real apple.com should load after tapping.
        browserScreen.assertAddressBarContains(value: WebStrings.appleDotCom)
        // The attacker-controlled URL must not remain displayed or be the destination.
        browserScreen.assertAddressBarDoesNotContain(WebStrings.spoofClickMeHost)
    }

    /// The form fields are matched through their rendered labels: iOS 16 WebKit does not apply the
    /// `<label for=>` association to the input itself, leaving the field with no accessibility label.
    private func validateURLAndPageContent(URL: String, elementsShouldExists: Bool) {
        browserScreen.assertAddressBarContains(value: URL)
        browserScreen.assertWebViewElements(
            [
                (.staticText, WebStrings.demoText),
                (.staticText, WebStrings.usernameField),
                (.staticText, WebStrings.passwordField2)
            ],
            shouldExist: elementsShouldExists
        )
    }
}
