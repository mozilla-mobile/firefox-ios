// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class PDFScreen {
    private let app: XCUIApplication
    private let sel: PDFSelectorsSet

    init(app: XCUIApplication, selectors: PDFSelectorsSet = PDFSelectors()) {
        self.app = app
        self.sel = selectors
    }

    private var webView: XCUIElement {
        return sel.WEB_VIEW.element(in: app)
    }

    func tapOnLinkInPdf(atIndex index: Int) {
        let allLinks = webView.links

        // Wait for at least one link to exist before trying to access the index
        BaseTestCase().mozWaitForElementToExist(allLinks.firstMatch)

        // Access the specific link by its index from the query
        let linkElement = allLinks.element(boundBy: index)

        BaseTestCase().mozWaitForElementToExist(linkElement)
        linkElement.tapOnApp()
    }

    func swipeUpOnDocument() {
        webView.swipeUp()
    }

    func swipeDownOnDocument() {
        webView.swipeDown()
    }

    func assertPageCounterExists() {
        BaseTestCase().mozWaitForElementToExist(sel.PAGE_COUNTER.element(in: app))
    }

    func longPressOnLink(atIndex index: Int) {
        let link = webView.links.element(boundBy: index)
        BaseTestCase().mozWaitForElementToExist(link)
        let startCoordinate = link.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let endCoordinate = link.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        startCoordinate.press(forDuration: 3, thenDragTo: endCoordinate)
    }

    /// Checks the options of the link menu, which iOS 26 reduced and iOS 27 changed again.
    func assertLinkContextMenuDisplayed(linkURL: String) {
        var options = [sel.LINK_MENU_COPY]
        if #unavailable(iOS 26) {
            options += [sel.linkMenuTitle(linkURL), sel.LINK_MENU_OPEN, sel.LINK_MENU_ADD_TO_READING_LIST]
        }
        if #available(iOS 27, *) {
            options.append(sel.LINK_MENU_OPEN_LINK)
        } else {
            options.append(sel.LINK_MENU_SHARE)
        }
        BaseTestCase().waitForElementsToExist(options.map { $0.element(in: app) })
    }

    /// Only available below iOS 26, where the link menu still offers Add to Reading List.
    func addLinkToReadingListFromLinkMenu(linkURL: String) {
        BaseTestCase().mozWaitForElementToExist(sel.linkMenuTitle(linkURL).element(in: app))
        sel.LINK_MENU_ADD_TO_READING_LIST.element(in: app).waitAndTap()
    }
}
