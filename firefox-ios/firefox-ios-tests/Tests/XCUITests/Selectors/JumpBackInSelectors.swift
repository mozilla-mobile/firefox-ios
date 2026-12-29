// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

protocol JumpBackInSelectorsSet {
    var SECTION_TITLE: Selector { get }
    var ITEM_CELL: Selector { get }
    var OPEN_IN_NEW_TAB: Selector { get }
    var OPEN_IN_PRIVATE_TAB: Selector { get }
    var BOOKMARK: Selector { get }
    var SHARE: Selector { get }
    var all: [Selector] { get }
}

struct JumpBackInSelectors: JumpBackInSelectorsSet {
    private enum IDs {
        static let sectionTitle = AccessibilityIdentifiers.FirefoxHomepage.SectionTitles.jumpBackIn
        static let itemCell = AccessibilityIdentifiers.FirefoxHomepage.JumpBackIn.itemCell
        static let openInNewTab = AccessibilityIdentifiers.FirefoxHomepage.JumpBackIn.ContextMenu.openInNewTab
        static let openInPrivateTab = AccessibilityIdentifiers.FirefoxHomepage.JumpBackIn.ContextMenu.openInPrivateTab
        static let bookmark = AccessibilityIdentifiers.FirefoxHomepage.JumpBackIn.ContextMenu.bookmark
        static let share = AccessibilityIdentifiers.FirefoxHomepage.JumpBackIn.ContextMenu.share
    }

    let SECTION_TITLE = Selector.staticTextId(
        IDs.sectionTitle,
        description: "Jump Back In section title",
        groups: ["jumpBackIn"]
    )

    let ITEM_CELL = Selector.cellById(
        IDs.itemCell,
        description: "Jump Back In item cell",
        groups: ["jumpBackIn"]
    )

    let OPEN_IN_NEW_TAB = Selector.buttonId(
        IDs.openInNewTab,
        description: "Open in New Tab option in the Jump Back In context menu",
        groups: ["jumpBackIn", "contextMenu"]
    )

    let OPEN_IN_PRIVATE_TAB = Selector.buttonId(
        IDs.openInPrivateTab,
        description: "Open in Private Tab option in the Jump Back In context menu",
        groups: ["jumpBackIn", "contextMenu"]
    )

    let BOOKMARK = Selector.buttonId(
        IDs.bookmark,
        description: "Bookmark option in the Jump Back In context menu",
        groups: ["jumpBackIn", "contextMenu"]
    )

    let SHARE = Selector.buttonId(
        IDs.share,
        description: "Share option in the Jump Back In context menu",
        groups: ["jumpBackIn", "contextMenu"]
    )

    var all: [Selector] { [SECTION_TITLE, ITEM_CELL, OPEN_IN_NEW_TAB, OPEN_IN_PRIVATE_TAB, BOOKMARK, SHARE] }
}
