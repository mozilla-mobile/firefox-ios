// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common

let PDF_website = [
    "url": "https://storage.googleapis.com/mobile_test_assets/public/pdf-test.pdf",
    "urlValue": "yukon.ca",
    "pdfValue": "storage.googleapis.com",
    "bookmarkLabel": "https://storage.googleapis.com/mobile_test_assets/public/pdf-test.pdf",
    "longUrlValue": "http://www.education.gov.yk.ca/",
    "secondUrl": "https://storage.googleapis.com/mobile_test_assets/public/lorem_ipsum.pdf",
    "tabTitle": "pdf-test.pdf",
    "secondTabTitle": "lorem_ipsum.pdf"
]

let largePDF1 = [
    "url": "https://storage.googleapis.com/mobile_test_assets/public/50MB-TESTFILE.ORG.pdf",
    "pdfValue": "storage.googleapis.com"
]
let largePDF2 = [
    "url": "https://storage.googleapis.com/mobile_test_assets/public/20MB-TESTFILE.ORG.pdf",
    "pdfValue": "storage.googleapis.com"
]

class BrowsingPDFTests: BaseTestCase {
    private var topSites: TopSitesScreen!
    private var browser: BrowserScreen!
    private var pdf: PDFScreen!
    private var library: LibraryScreen!
    private var tabTrayScreen: TabTrayScreen!
    private var toolbarScreen: ToolbarScreen!
    private var mainMenuScreen: MainMenuScreen!
    private var readingListScreen: ReadingListScreen!

    override func setUp() async throws {
        // Test name looks like: "[Class testFunc]", parse out the function name
        try await super.setUp()
        topSites = TopSitesScreen(app: app)
        pdf = PDFScreen(app: app)
        browser = BrowserScreen(app: app)
        library = LibraryScreen(app: app)
        tabTrayScreen = TabTrayScreen(app: app)
        toolbarScreen = ToolbarScreen(app: app)
        mainMenuScreen = MainMenuScreen(app: app)
        readingListScreen = ReadingListScreen(app: app)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307116
    func testOpenPDFViewer() {
        browser.openURL(PDF_website["url"]!)
        waitUntilPageLoad()
        browser.assertAddressBarContains(value: PDF_website["pdfValue"]!)
        // Swipe Up and Down
        pdf.swipeUpOnDocument()
        pdf.assertPageCounterExists()
        pdf.swipeDownOnDocument()
        pdf.assertPageCounterExists()
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307117
    func testOpenLinkFromPDF() {
        // Sometimes the test fails before opening the URL. Let's make sure the homepage is ready
        topSites.assertVisible()

        // Open the PDF URL and wait for the page to load
        browser.openURL(PDF_website["url"]!)
        waitUntilPageLoad()

        // Tap on a link within the PDF and check that the website is shown
        pdf.tapOnLinkInPdf(atIndex: 0)
        waitUntilPageLoad()

        // Handle potential human verification step
        browser.handleHumanVerification()

        // Assert that the browser is at the correct URL
        browser.assertAddressBarContains(value: PDF_website["urlValue"]!)

        // Go back to the PDF view
        browser.tapBackButton()

        // Assert that the browser is back at the PDF URL
        browser.assertAddressBarContains(value: PDF_website["pdfValue"]!)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307118
    func testLongPressOnPDFLink() {
        browser.openURL(PDF_website["url"]!)
        waitUntilPageLoad()
        // Long press on a link on the pdf and check the options shown
        pdf.longPressOnLink(atIndex: 0)
        pdf.assertLinkContextMenuDisplayed(linkURL: PDF_website["longUrlValue"]!)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307119
    // Regression
    func testLongPressOnPDFLinkToAddToReadingList() {
        browser.openURL(PDF_website["url"]!)
        waitUntilPageLoad()
        // Long press on a link on the pdf and check the options shown
        pdf.longPressOnLink(atIndex: 0)

        if #unavailable(iOS 26) {
            pdf.addLinkToReadingListFromLinkMenu(linkURL: PDF_website["longUrlValue"]!)

            // Go to reading list and check that the item is there
            toolbarScreen.tapSettingsMenuButton()
            mainMenuScreen.tapBookmarks()
            library.selectPanel(.readingList)
            readingListScreen.waitForArticle(PDF_website["longUrlValue"]!)
        }
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307120
    // Smoketest
    func testPinPDFtoTopSites() {
        // 1. Open a PDF and pin it to Top Sites.
        browser.openURL(PDF_website["url"]!)
        waitUntilPageLoad()

        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.expandMenuIfNeeded()
        mainMenuScreen.tapAddToShortcuts()

        // 2. Go to the homepage and verify the PDF is pinned.
        toolbarScreen.openNewTabFromTabTray()

        // Wait for the pinned item to exist on the Top Sites screen.
        let bookmarkLabel = PDF_website["bookmarkLabel"]!
        topSites.assertTopSiteExists(named: bookmarkLabel)

        // 3. Open the PDF from the pinned site and verify the URL.
        // Tap on the pinned PDF item.
        topSites.tapOnPinnedSite(named: bookmarkLabel)
        waitUntilPageLoad()

        // Assert the browser is showing the correct PDF URL.
        browser.assertAddressBarContains(value: PDF_website["pdfValue"]!)

        // 4. Go back to the homepage and unpin the item.
        toolbarScreen.openNewTabFromTabTray()
        topSites.assertTopSiteExists(named: bookmarkLabel)

        // Long-press the pinned site to open the context menu.
        topSites.longPressOnPinnedSite(named: bookmarkLabel)

        // Remove the pinned site via the context menu.
        topSites.tapUnpin()

        // 5. Verify the item has been unpinned.
        topSites.assertTopSiteDoesNotExist(named: bookmarkLabel)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/2307121
    // Smoketest
    func testBookmarkPDF() {
        // Open the PDF URL and wait for the page to load
        browser.openURL(PDF_website["url"]!)
        waitUntilPageLoad()
        waitForTabsButton()

        // Navigate to the browser menu and perform the bookmark action
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.tapBookmarkPage()
        waitForTabsButton()

        // Navigate to the bookmarks section
        toolbarScreen.tapSettingsMenuButton()
        mainMenuScreen.tapBookmarks()

        // Assert that the bookmarked item exists
        library.assertBookmarkExists(named: PDF_website["bookmarkLabel"]!)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3168443
    // Regression
    func testSwitchTabsWhileDownloadingPDF() {
        // Step 1: Open a large PDF in a tab. The PDF starts downloading.
        browser.openURL(largePDF1["url"]!)
        waitUntilDownloadStarts()

        // Step 2: Switch to another tab and open another large PDF. All PDF files load properly.
        waitForTabsButton()
        toolbarScreen.openNewTabFromTabTray()
        browser.openURL(largePDF2["url"]!)
        waitUntilPageLoad(timeout: TIMEOUT_LONG)
        browser.assertAddressBarContains(value: largePDF2["pdfValue"]!, timeout: PDF_TIMEOUT)

        // Step 3: Return to the first PDF tab. It should be loading or loaded.
        openTabTray()
        tabTrayScreen.tapTabAtIndex(index: 0)
        waitUntilPageLoad(timeout: TIMEOUT_LONG)
        browser.assertAddressBarContains(value: largePDF1["pdfValue"]!, timeout: PDF_TIMEOUT)
    }

    // https://mozilla.testrail.io/index.php?/cases/view/3168439
    // Regression
    func testTabNameForPDFIsTheFileName() {
        // 1. Open a PDF and check the tab is named after the file, not after the file URL
        browser.openURL(PDF_website["url"]!)
        waitUntilPageLoad()
        waitForTabsButton()
        openTabTray()
        tabTrayScreen.assertSomeTabTitleContains(PDF_website["tabTitle"]!)
        tabTrayScreen.assertNoTabTitleContains("file://")

        // 2. Open a second PDF in a new tab, each tab keeps the name of its own file
        tabTrayScreen.tapOnNewTabButton()
        browser.openURL(PDF_website["secondUrl"]!)
        waitUntilPageLoad()
        waitForTabsButton()
        openTabTray()
        tabTrayScreen.assertSomeTabTitleContains(PDF_website["secondTabTitle"]!)
        tabTrayScreen.assertSomeTabTitleContains(PDF_website["tabTitle"]!)
        tabTrayScreen.assertNoTabTitleContains("file://")
    }

    private func openTabTray() {
        toolbarScreen.tapOnTabsButton()
        tabTrayScreen.assertNewTabButtonExist()
    }
}
