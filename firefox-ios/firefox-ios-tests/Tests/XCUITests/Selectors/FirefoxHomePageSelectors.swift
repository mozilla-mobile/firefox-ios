// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

protocol FirefoxHomePageSelectorsSet {
    var TOPSITES_ITEMCELL: Selector { get }
    var BOOKMARKS_ITEMCELL: Selector { get }
    var BOOKMARKS_SHOW_ALL_BUTTON: Selector { get }
    var BOOKMARKS_OPEN_IN_NEW_TAB: Selector { get }
    var BOOKMARKS_OPEN_IN_PRIVATE_TAB: Selector { get }
    var BOOKMARKS_REMOVE_BOOKMARK: Selector { get }
    var BOOKMARKS_SHARE: Selector { get }
    var all: [Selector] { get }
}

struct FirefoxHomePageSelectors: FirefoxHomePageSelectorsSet {
    private enum IDs {
        static let topSites_ItemCell = AccessibilityIdentifiers.FirefoxHomepage.TopSites.itemCell
        static let bookmarks_ItemCell = AccessibilityIdentifiers.FirefoxHomepage.Bookmarks.itemCell
        static let bookmarks_ShowAllButton = AccessibilityIdentifiers.FirefoxHomepage.MoreButtons.bookmarks
        static let bookmarks_OpenInNewTab = AccessibilityIdentifiers.FirefoxHomepage.Bookmarks.ContextMenu.openInNewTab
        static let bookmarks_OpenInPrivateTab =
            AccessibilityIdentifiers.FirefoxHomepage.Bookmarks.ContextMenu.openInPrivateTab
        static let bookmarks_RemoveBookmark = AccessibilityIdentifiers.FirefoxHomepage.Bookmarks.ContextMenu.removeBookmark
        static let bookmarks_Share = AccessibilityIdentifiers.FirefoxHomepage.Bookmarks.ContextMenu.share
    }

    let TOPSITES_ITEMCELL = Selector.linkById(
        IDs.topSites_ItemCell,
        description: "Top Site link cell inside the collection view",
        groups: ["FxHomepage"]
    )

    let BOOKMARKS_ITEMCELL = Selector.cellById(
        IDs.bookmarks_ItemCell,
        description: "Bookmark link cell inside the collection view",
        groups: ["FxHomepage"]
    )

    // The header button is titled "Show All"; matched by identifier so the title can change freely.
    let BOOKMARKS_SHOW_ALL_BUTTON = Selector.buttonId(
        IDs.bookmarks_ShowAllButton,
        description: "Show All button in the homepage Bookmarks section header",
        groups: ["FxHomepage"]
    )

    let BOOKMARKS_OPEN_IN_NEW_TAB = Selector.buttonId(
        IDs.bookmarks_OpenInNewTab,
        description: "Open in New Tab option in the homepage Bookmarks context menu",
        groups: ["FxHomepage"]
    )

    let BOOKMARKS_OPEN_IN_PRIVATE_TAB = Selector.buttonId(
        IDs.bookmarks_OpenInPrivateTab,
        description: "Open in Private Tab option in the homepage Bookmarks context menu",
        groups: ["FxHomepage"]
    )

    let BOOKMARKS_REMOVE_BOOKMARK = Selector.buttonId(
        IDs.bookmarks_RemoveBookmark,
        description: "Remove Bookmark option in the homepage Bookmarks context menu",
        groups: ["FxHomepage"]
    )

    let BOOKMARKS_SHARE = Selector.buttonId(
        IDs.bookmarks_Share,
        description: "Share option in the homepage Bookmarks context menu",
        groups: ["FxHomepage"]
    )

    var all: [Selector] {
        [
            TOPSITES_ITEMCELL,
            BOOKMARKS_ITEMCELL,
            BOOKMARKS_SHOW_ALL_BUTTON,
            BOOKMARKS_OPEN_IN_NEW_TAB,
            BOOKMARKS_OPEN_IN_PRIVATE_TAB,
            BOOKMARKS_REMOVE_BOOKMARK,
            BOOKMARKS_SHARE
        ]
    }
}
