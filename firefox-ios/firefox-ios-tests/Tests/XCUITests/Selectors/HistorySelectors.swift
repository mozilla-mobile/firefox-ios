// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

protocol HistorySelectorsSet {
    var HISTORY_ENTRY_EXAMPLE: Selector { get }
    var HISTORY_ENTRY_MOZILLA: Selector { get }
    var HISTORY_TABLE: Selector { get }
    var DELETE_BUTTON: Selector { get }
    var EMPTY_RECENTLY_CLOSED_MSG: Selector { get }
    var SHARE_OPTION: Selector { get }
    var RECENTLY_CLOSED_OPEN_IN_NEW_TAB_OPTION: Selector { get }
    var RECENTLY_CLOSED_OPEN_IN_PRIVATE_TAB_OPTION: Selector { get }
    var all: [Selector] { get }
}

struct HistorySelectors: HistorySelectorsSet {
    private enum IDs {
        static let exampleEntry = "https://example.com/"
        static let mozillaEntry = "Internet for people, not profit"
        static let deleteButton = "Delete"
        static let emptyMsg     = emptyRecentlyClosedMesg
        static let tableViewId  = AccessibilityIdentifiers.LibraryPanels.HistoryPanel.tableView
        static let shareOption = AccessibilityIdentifiers.LibraryPanels.HistoryPanel.ContextMenu.share
        static let recentlyClosedOpenInNewTabOption =
            AccessibilityIdentifiers.LibraryPanels.RecentlyClosedTabsPanel.ContextMenu.openInNewTab
        static let recentlyClosedOpenInPrivateTabOption =
            AccessibilityIdentifiers.LibraryPanels.RecentlyClosedTabsPanel.ContextMenu.openInPrivateTab
    }

    let HISTORY_ENTRY_EXAMPLE = Selector.staticTextByExactLabel(
        IDs.exampleEntry,
        description: "History entry for example.com",
        groups: ["library", "history"]
    )

    var HISTORY_ENTRY_MOZILLA: Selector {
        Selector.element(
            .staticText,
            in: HISTORY_TABLE,
            matching: NSPredicate(format: "label CONTAINS %@", IDs.mozillaEntry),
            value: IDs.mozillaEntry,
            description: "History entry for mozilla.org",
            groups: ["library", "history"]
        )
    }

    let HISTORY_TABLE = Selector.tableIdOrLabel(
        IDs.tableViewId,
        description: "History panel table",
        groups: ["library", "history"]
    )

    let DELETE_BUTTON = Selector.buttonByLabel(
        IDs.deleteButton,
        description: "Delete button after swiping history entry",
        groups: ["library", "history"]
    )

    let EMPTY_RECENTLY_CLOSED_MSG = Selector.staticTextByExactLabel(
        IDs.emptyMsg,
        description: "Empty message shown when history is cleared",
        groups: ["library", "history"]
    )

    let SHARE_OPTION = Selector.buttonId(
        IDs.shareOption,
        description: "Share option in the History context menu",
        groups: ["history"]
    )

    let RECENTLY_CLOSED_OPEN_IN_NEW_TAB_OPTION = Selector.buttonId(
        IDs.recentlyClosedOpenInNewTabOption,
        description: "Open in New Tab option in the Recently Closed context menu",
        groups: ["history"]
    )

    let RECENTLY_CLOSED_OPEN_IN_PRIVATE_TAB_OPTION = Selector.buttonId(
        IDs.recentlyClosedOpenInPrivateTabOption,
        description: "Open in a Private Tab option in the Recently Closed context menu",
        groups: ["history"]
    )

    var all: [Selector] {
        [HISTORY_ENTRY_EXAMPLE, HISTORY_ENTRY_MOZILLA, HISTORY_TABLE, DELETE_BUTTON, EMPTY_RECENTLY_CLOSED_MSG,
         SHARE_OPTION, RECENTLY_CLOSED_OPEN_IN_NEW_TAB_OPTION, RECENTLY_CLOSED_OPEN_IN_PRIVATE_TAB_OPTION]
    }
}
