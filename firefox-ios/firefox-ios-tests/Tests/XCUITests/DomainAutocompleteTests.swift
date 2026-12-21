// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

let website = [
    "url": "mozilla.org",
    "value": "mozilla.org",
    "subDomain": "https://www.mozilla.org/en-US/firefox/products"
]

let websiteExample = [
    "url": "www.example.com",
    "value": "www.example.com"
]

class DomainAutocompleteTests: BaseTestCase {
    let testWithDB = [
        "test1Autocomplete",
        "test3AutocompleteDeletingChars",
        "test5NoMatches",
        "testMixedCaseAutocompletion",
        "testDeletingCharsUpdateTheResults"
    ]

    // This DB contains 3 entries mozilla.com/github.com/git.es
    let historyDB = "browserAutocomplete-places.db"

    private var browserScreen: BrowserScreen!
    private var toolbarScreen: ToolbarScreen!
    private var tabTrayScreen: TabTrayScreen!
    private var topSitesScreen: TopSitesScreen!

    override func setUp() async throws {
        // Test name looks like: "[Class testFunc]", parse out the function name
        let parts = name.replacingOccurrences(of: "]", with: "").split(separator: " ")
        let key = String(parts[1])
        if testWithDB.contains(key) {
            // for the current test name, add the db fixture used
            launchArguments = [LaunchArguments.SkipIntro,
                               LaunchArguments.SkipWhatsNew,
                               LaunchArguments.SkipETPCoverSheet,
                               LaunchArguments.LoadDatabasePrefix + historyDB,
                               LaunchArguments.SkipContextualHints,
                               LaunchArguments.SkipTermsOfUse,
                               LaunchArguments.DisableAnimations]
        }
        try await super.setUp()
        browserScreen = BrowserScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        tabTrayScreen = TabTrayScreen(app: app)
        topSitesScreen = TopSitesScreen(app: app)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2334558
    // Regression
    func test1Autocomplete() {
        // Basic autocompletion cases
        visitMozillaAndCloseAllTabs()
        browserScreen.tapAddressBar()
        browserScreen.typeOnSearchBar(text: "moz")
        browserScreen.assertAddressBarValueEquals(website["value"]!)

        // Enter the complete website and check that there is not more text added, just what user typed
        browserScreen.clearURL()
        browserScreen.typeOnSearchBar(text: website["value"]!)
        browserScreen.assertAddressBarValueEquals(website["value"]!)
    }

    // Test that deleting characters works correctly with autocomplete
    // https://mozilla.testrail.io/index.php?/cases/view/2334647
    // Regression
    func test3AutocompleteDeletingChars() {
        visitMozillaAndCloseAllTabs()
        browserScreen.tapAddressBar()
        browserScreen.typeOnSearchBar(text: "moz")
        browserScreen.assertAddressBarContains(value: "mozilla.org")

        // First delete the autocompleted part
        browserScreen.typeOnSearchBar(text: "\u{0008}")
        browserScreen.assertAddressBarValueStaysEqual("moz")
        // Then remove an extra char and check that the autocompletion stops working
        browserScreen.typeOnSearchBar(text: "\u{0008}")
        browserScreen.assertAddressBarValueStaysEqual("mo")
        // Then write another letter and the autocompletion works again
        browserScreen.typeOnSearchBar(text: "z")
        browserScreen.assertAddressBarContains(value: "moz")

        if #available(iOS 16, *) {
            browserScreen.assertAddressBarValueEquals(website["value"]!)
        }
    }
    // Delete the entire string and verify that the home panels are shown again.
    // https://mozilla.testrail.io/index.php?/cases/view/2334648
    func test6DeleteEntireString() {
        browserScreen.tapAddressBar()
        browserScreen.typeOnSearchBar(text: "www.moz")
        browserScreen.clearURL()

        // Check that the address field is empty and that the home panels are shown
        browserScreen.assertAddressBarValueEquals("Search or enter address")
        topSitesScreen.assertVisible()
    }

    // Ensure that the scheme is included in the autocompletion.
    // https://mozilla.testrail.io/index.php?/cases/view/2334649
    func test4EnsureSchemeIncludedAutocompletion() {
        browserScreen.navigateToURLAndAssertAddressBarContains(websiteExample["url"]!, host: "example.com")
        waitUntilPageLoad()
        browserScreen.tapAddressBar()
        browserScreen.typeOnSearchBar(text: "ex")
        if #available(iOS 16, *) {
            browserScreen.assertAddressBarValueEquals("example.com")
        }
    }

    // Non-matches.
    // https://mozilla.testrail.io/index.php?/cases/view/2334650
    // Regression
    func test5NoMatches() {
        browserScreen.navigateToURLAndAssertAddressBarContains(
            "https://mozilla.github.io/form-fill-examples/basic.html",
            host: "mozilla.github.io"
        )
        waitUntilPageLoad()
        browserScreen.tapAddressBar()
        browserScreen.typeOnSearchBar(text: "baz")
        // Check there is not more text added, just what user typed
        browserScreen.assertAddressBarValueStaysEqual("baz")

        // Ensure we don't match against TLDs, other characters (., :, /),
        // strings that don't start a word or words outside of the domain
        for typedText in [".com", ".", ":", "/", "tter", "login"] {
            browserScreen.clearURL()
            browserScreen.typeOnSearchBar(text: typedText)
            browserScreen.assertAddressBarValueStaysEqual(typedText)
        }
    }

    // Test default domains.
    // https://mozilla.testrail.io/index.php?/cases/view/2334651
    // Regression
    func test2DefaultDomains() {
        browserScreen.tapAddressBar()
        browserScreen.typeOnSearchBar(text: "a")
        browserScreen.assertAddressBarValueStaysEqual("a")

        browserScreen.clearURL()
        browserScreen.typeOnSearchBar(text: "an")
        browserScreen.assertAddressBarValueStaysEqual("an")

        browserScreen.clearURL()
        browserScreen.typeOnSearchBar(text: "anc")
        browserScreen.assertAddressBarValueStaysEqual("anc")
    }

    // Test mixed case autocompletion.
    // https://mozilla.testrail.io/index.php?/cases/view/2334653
    func testMixedCaseAutocompletion() {
        browserScreen.tapAddressBar()
        browserScreen.typeOnSearchBar(text: "MoZ")
        browserScreen.assertAddressBarValueEquals("MoZilla.org")

        // Test that leading spaces still show suggestions.
        browserScreen.clearURL()
        browserScreen.typeOnSearchBar(text: "    moz")
        browserScreen.assertAddressBarValueEquals("    mozilla.org")

        // Test that trailing spaces do *not* show suggestions.
        browserScreen.clearURL()
        browserScreen.typeOnSearchBar(text: "    moz ")
        // No autocompletion, just what user typed
        browserScreen.assertAddressBarValueStaysEqual("    moz ")
    }

    // The autocomplete does not display the history item from the DB. Workaround is to manually visit "mozilla.org".
    private func visitMozillaAndCloseAllTabs() {
        browserScreen.navigateToURLAndAssertAddressBarContains(website["url"]!, host: website["value"]!)
        waitUntilPageLoad()
        toolbarScreen.openTabTray()
        tabTrayScreen.closeAllTabs()
    }
}
