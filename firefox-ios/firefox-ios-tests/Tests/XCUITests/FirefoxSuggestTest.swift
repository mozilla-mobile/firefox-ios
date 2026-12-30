// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

class FirefoxSuggestTest: BaseTestCase {
    private var browserScreen: BrowserScreen!
    private var searchScreen: SearchScreen!

    override func setUp() async throws {
        try await super.setUp()
        if !isFennec {
            throw XCTSkip("Skipping FirefoxSuggestTest on Firefox or FirefoxBeta schemas")
        }
        browserScreen = BrowserScreen(app: app)
        searchScreen = SearchScreen(app: app)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2360075
    // Regression
    func testFirefoxSuggestExists() {
        // Firefox Suggest only appears once a search has been performed for the same text,
        // so perform the search first and then search again with the same text.
        browserScreen.tapOnAddressBar()
        browserScreen.typeOnSearchBar(text: "sho\n")

        browserScreen.tapOnAddressBar()
        browserScreen.typeOnSearchBar(text: "sho")
        searchScreen.assertSearchTableVisible()
        searchScreen.assertSearchSectionVisible(with: "Google")
        browserScreen.assertFirefoxSuggestHeader()
    }
}
