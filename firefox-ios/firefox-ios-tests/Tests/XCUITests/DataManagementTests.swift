// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

class DataManagementTests: BaseTestCase {
    private var browserScreen: BrowserScreen!
    private var settingScreen: SettingScreen!
    private var toolbarScreen: ToolbarScreen!
    private var websiteDataScreen: WebsiteDataScreen!

    // localtest.me resolves to 127.0.0.1 through public DNS, so both sites are served by the local test server
    private let firstSiteHost = "localhost"
    private let secondSiteHost = "localtest.me"

    override func setUp() async throws {
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
        settingScreen = SettingScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        websiteDataScreen = WebsiteDataScreen(app: app)
    }

    // Testing the search bar, and clear website data option
    // https://mozilla.testrail.io/index.php?/cases/view/2307015
    // Regression
    func testWebSiteDataOptions() {
        createWebsiteDataForBothSites()
        openWebsiteData()
        websiteDataScreen.assertWebsiteDataRowExists(host: firstSiteHost)
        websiteDataScreen.assertWebsiteDataRowExists(host: secondSiteHost)

        websiteDataScreen.clearWebsiteData(host: firstSiteHost)
        websiteDataScreen.assertWebsiteDataRowDoesNotExist(host: firstSiteHost)
        websiteDataScreen.assertWebsiteDataRowExists(host: secondSiteHost)

        websiteDataScreen.tapClearAllAndConfirm()
        websiteDataScreen.assertAllWebsiteDataCleared()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307017
    // Smoketest
    func testWebSiteDataEnterFirstTime() {
        openWebsiteData()
        websiteDataScreen.clearAllWebsiteData()
        browserScreen.navigateToURL("example.com")
        waitUntilPageLoad()
        openWebsiteData()
        websiteDataScreen.assertWebsiteDataRowExists(host: "example.com")
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2802088
    // Regression
    func testFilterWebsiteData() {
        createWebsiteDataForBothSites()
        openWebsiteData()
        websiteDataScreen.assertWebsiteDataRowExists(host: firstSiteHost)
        websiteDataScreen.assertWebsiteDataRowExists(host: secondSiteHost)

        websiteDataScreen.filterSites(by: "localtest")
        websiteDataScreen.assertOnlyFilterResult(host: secondSiteHost)

        websiteDataScreen.cancelFilter()
        websiteDataScreen.assertWebsiteDataRowExists(host: firstSiteHost)
        websiteDataScreen.assertWebsiteDataRowExists(host: secondSiteHost)
    }

    private func openWebsiteData() {
        toolbarScreen.openSettingsFromMenu()
        settingScreen.openWebsiteData()
    }

    private func createWebsiteDataForBothSites() {
        openWebsiteData()
        websiteDataScreen.clearAllWebsiteData()
        for host in [firstSiteHost, secondSiteHost] {
            browserScreen.navigateToURL("http://\(host):\(serverPort)/test-fixture/\(TestPages.cookieStore)")
            waitUntilPageLoad()
            // The previous site is logged in, so this can only pass once the new page has loaded
            browserScreen.assertCookiePageLoggedOut()
            browserScreen.logInOnCookiePage()
        }
    }
}
