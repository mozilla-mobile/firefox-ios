// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

protocol PDFSelectorsSet {
    var WEB_VIEW: Selector { get }
    var PAGE_COUNTER: Selector { get }
    var LINK_MENU_OPEN: Selector { get }
    var LINK_MENU_ADD_TO_READING_LIST: Selector { get }
    var LINK_MENU_COPY: Selector { get }
    var LINK_MENU_SHARE: Selector { get }
    var LINK_MENU_OPEN_LINK: Selector { get }
    func linkInWebView(atIndex index: Int) -> Selector
    func linkMenuTitle(_ url: String) -> Selector
    var all: [Selector] { get }
}

struct PDFSelectors: PDFSelectorsSet {
    private enum IDs {
        static let pageCounter = "1 of 1"
        static let open = "Open"
        static let addToReadingList = "Add to Reading List"
        static let share = "Share…"
        static let openLink = "Open Link"

        static var copy: String {
            if #available(iOS 26, *) { return "Copy" }
            if #available(iOS 16, *) { return "Copy Link" }
            return "Copy"
        }
    }

    let WEB_VIEW = Selector.webView(
        description: "The main web view for displaying the PDF",
        groups: ["pdf"]
    )

    let PAGE_COUNTER = Selector.staticTextByLabel(
        IDs.pageCounter,
        description: "Page counter of a single-page PDF",
        groups: ["pdf"]
    )

    let LINK_MENU_OPEN = Selector.buttonByLabel(
        IDs.open,
        description: "Open option in the PDF link context menu (below iOS 26)",
        groups: ["pdf", "contextmenu"]
    )

    let LINK_MENU_ADD_TO_READING_LIST = Selector.buttonByLabel(
        IDs.addToReadingList,
        description: "Add to Reading List option in the PDF link context menu (below iOS 26)",
        groups: ["pdf", "contextmenu"]
    )

    let LINK_MENU_COPY = Selector.menuItemOrButtonByLabel(
        IDs.copy,
        description: "Copy option in the PDF link context menu",
        groups: ["pdf", "contextmenu"]
    )

    let LINK_MENU_SHARE = Selector.menuItemOrButtonByLabel(
        IDs.share,
        description: "Share option in the PDF link context menu (below iOS 27)",
        groups: ["pdf", "contextmenu"]
    )

    let LINK_MENU_OPEN_LINK = Selector.menuItemOrButtonByLabel(
        IDs.openLink,
        description: "Open Link option in the PDF link context menu (iOS 27+)",
        groups: ["pdf", "contextmenu"]
    )

    func linkInWebView(atIndex index: Int) -> Selector {
        return Selector.link(
            description: "A link within the PDF web view at index \(index)",
            groups: ["pdf"]
        )
    }

    func linkMenuTitle(_ url: String) -> Selector {
        Selector.staticTextByLabel(
            url,
            description: "URL shown at the top of the PDF link context menu (below iOS 26)",
            groups: ["pdf", "contextmenu"]
        )
    }

    var all: [Selector] {
        return [WEB_VIEW, PAGE_COUNTER, LINK_MENU_OPEN, LINK_MENU_ADD_TO_READING_LIST, LINK_MENU_COPY,
                LINK_MENU_SHARE, LINK_MENU_OPEN_LINK]
    }
}
