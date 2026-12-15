// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

protocol LibrarySelectorsSet {
    var BOOKMARKS_LIST: Selector { get }
    var DELETE_BUTTON: Selector { get }
    var SIGN_IN_BUTTON: Selector { get }
    var BOOKMARK_EMPTY_STATE: Selector { get }
    var EDIT_BUTTON: Selector { get }
    var DONE_BUTTON: Selector { get }
    var BOTTOM_LEFT_BUTTON: Selector { get }
    var BOTTOM_SEARCH_BUTTON: Selector { get }
    var TITLE_TEXT_FIELD: Selector { get }
    var BOOKMARKS_FOLDER: Selector { get }
    var SAVE_BUTTON: Selector { get }
    var BACK_BUTTON: Selector { get }
    var BACK_BUTTON_iOS18: Selector { get }
    var GENERAL_BACK_BUTTON: Selector { get }
    var BOOKMARK_BACK_BUTTON: Selector { get }
    var OPEN_IN_NEW_TAB_OPTION: Selector { get }
    var OPEN_IN_PRIVATE_TAB_OPTION: Selector { get }
    var EDIT_BOOKMARK_OPTION: Selector { get }
    var ADD_TO_SHORTCUTS_OPTION: Selector { get }
    var REMOVE_BOOKMARK_OPTION: Selector { get }
    var SHARE_OPTION: Selector { get }
    var DELETE_FOLDER_OPTION: Selector { get }
    var SEGMENTED_CONTROL: Selector { get }
    var all: [Selector] { get }
}

struct LibrarySelectors: LibrarySelectorsSet {
    private enum IDs {
        static let bookMarkPanel = AccessibilityIdentifiers.LibraryPanels.BookmarksPanel.self
        static let bookmarksList = bookMarkPanel.tableView
        static let deleteButton = "Delete"
        static let signInButton = bookMarkPanel.emptyStateSignInButton
        static let bookmarkEmptyState = AccessibilityIdentifiers.LibraryPanels.BookmarksPanel.emptyStateTitleLabel
        static let editButton = "Edit"
        static let doneButton = "Done"
        static let bottomLeftButton = AccessibilityIdentifiers.LibraryPanels.bottomLeftButton
        static let bottomSearchButton = AccessibilityIdentifiers.LibraryPanels.bottomSearchButton
        static let titleTextFields = AccessibilityIdentifiers.LibraryPanels.BookmarksPanel.titleTextField
        static let bookmarksFolder = AccessibilityIdentifiers.LibraryPanels.BookmarksPanel.bookmarksFolder
        static let saveButton = AccessibilityIdentifiers.LibraryPanels.BookmarksPanel.saveButton
        static let backButtoniOS26 = AccessibilityIdentifiers.Settings.Search.backButtoniOS26
        static let backButtoniOS18 = "Bookmarks"
        static let generalBackButton = AccessibilityIdentifiers.GeneralizedIdentifiers.back
        static let bookmarkBackButton = AccessibilityIdentifiers.LibraryPanels.topLeftButton
        static let segmentedControl = AccessibilityIdentifiers.LibraryPanels.segmentedControl
        static let contextMenu = AccessibilityIdentifiers.LibraryPanels.BookmarksPanel.ContextMenu.self
        static let openInNewTabOption = contextMenu.openInNewTab
        static let openInPrivateTabOption = contextMenu.openInPrivateTab
        static let editBookmarkOption = contextMenu.editBookmark
        static let addToShortcutsOption = contextMenu.addToShortcuts
        static let removeBookmarkOption = contextMenu.removeBookmark
        static let shareOption = contextMenu.share
        static let deleteFolderOption = contextMenu.deleteFolder
    }

    let BOOKMARKS_LIST = Selector.tableIdOrLabel(
        IDs.bookmarksList,
        description: "Bookmarks List table",
        groups: ["library", "bookmarks"]
    )

    let DELETE_BUTTON = Selector.buttonIdOrLabel(
        IDs.deleteButton,
        description: "Delete button in the bookmarks panel",
        groups: ["library", "bookmarks"]
    )

    let SIGN_IN_BUTTON = Selector.buttonIdOrLabel(
        IDs.signInButton,
        description: "Sign In button in the bookmarks panel empty state",
        groups: ["library", "bookmarks"]
    )

    let BACK_BUTTON = Selector.buttonId(
        IDs.backButtoniOS26,
        description: "Boomark new folder back button for iOS 26",
        groups: ["bookmark", "search"]
    )

    let BACK_BUTTON_iOS18 = Selector.buttonId(
        IDs.backButtoniOS18,
        description: "Boomark new folder back button for iOS 18 and lower",
        groups: ["bookmark", "search"]
    )

    let GENERAL_BACK_BUTTON = Selector.buttonInNavigationBarByLabel(
        IDs.generalBackButton,
        description: "Back button inside new folder for iOS 18 and lower",
        groups: ["bookmark", "search"]
    )

    let BOOKMARK_BACK_BUTTON = Selector.buttonInNavigationBarByLabel(
        IDs.bookmarkBackButton,
        description: "Back button inside new folder that navigates to main Bookmark view",
        groups: ["bookmark", "search"]
    )

    let BOOKMARK_EMPTY_STATE = Selector.staticTextId(
        IDs.bookmarkEmptyState,
        description: "Empty state text in the bookmarks panel",
        groups: ["library", "bookmarks"]
    )

    let EDIT_BUTTON = Selector.buttonId(
        IDs.editButton,
        description: "Edit right buttons in the library panels",
        groups: ["library"]
    )

    let DONE_BUTTON = Selector.buttonId(
        IDs.doneButton,
        description: "Done right buttons in the library panels",
        groups: ["library"]
    )

    let BOTTOM_LEFT_BUTTON = Selector.buttonId(
        IDs.bottomLeftButton,
        description: "Bottom left buttons in the library panels",
        groups: ["library"]
    )

    let BOTTOM_SEARCH_BUTTON = Selector.buttonId(
        IDs.bottomSearchButton,
        description: "Bottom search button in the library panels",
        groups: ["library", "bookmarks", "search"]
    )

    let TITLE_TEXT_FIELD = Selector.textFieldId(
        IDs.titleTextFields,
        description: "Title text field in the edit bookmark screen",
        groups: ["library", "bookmarks", "editBookmark"]
    )

    let BOOKMARKS_FOLDER = Selector.tableCellByLabel(
        IDs.bookmarksFolder,
        description: "Bookmarks folder cell in the bookmarks panel",
        groups: ["library", "bookmarks"]
    )

    let SAVE_BUTTON = Selector.buttonId(
        IDs.saveButton,
        description: "Save button in the edit bookmark screen",
        groups: ["library", "bookmarks", "editBookmark"]
    )

    let OPEN_IN_NEW_TAB_OPTION = Selector.buttonId(
        IDs.openInNewTabOption,
        description: "Open in New Tab option in the Bookmarks context menu",
        groups: ["library", "bookmarks"]
    )

    let OPEN_IN_PRIVATE_TAB_OPTION = Selector.buttonId(
        IDs.openInPrivateTabOption,
        description: "Open in a Private Tab option in the Bookmarks context menu",
        groups: ["library", "bookmarks"]
    )

    let EDIT_BOOKMARK_OPTION = Selector.buttonId(
        IDs.editBookmarkOption,
        description: "Edit Bookmark option in the Bookmarks context menu",
        groups: ["library", "bookmarks"]
    )

    let ADD_TO_SHORTCUTS_OPTION = Selector.buttonId(
        IDs.addToShortcutsOption,
        description: "Add to Shortcuts option in the Bookmarks context menu",
        groups: ["library", "bookmarks"]
    )

    let REMOVE_BOOKMARK_OPTION = Selector.buttonId(
        IDs.removeBookmarkOption,
        description: "Remove Bookmark option in the Bookmarks context menu",
        groups: ["library", "bookmarks"]
    )

    let SHARE_OPTION = Selector.buttonId(
        IDs.shareOption,
        description: "Share option in the Bookmarks context menu",
        groups: ["library", "bookmarks"]
    )

    let DELETE_FOLDER_OPTION = Selector.buttonId(
        IDs.deleteFolderOption,
        description: "Delete Folder option in the Bookmarks folder context menu",
        groups: ["library", "bookmarks"]
    )

    let SEGMENTED_CONTROL = Selector.anyElementById(
        IDs.segmentedControl,
        description: "Segmented control to switch between the Library panels",
        groups: ["library"]
    )

    var all: [Selector] { [BOOKMARKS_LIST, DELETE_BUTTON, SIGN_IN_BUTTON, BOOKMARK_EMPTY_STATE,
                           EDIT_BUTTON, BOTTOM_LEFT_BUTTON, BOTTOM_SEARCH_BUTTON, TITLE_TEXT_FIELD,
                           BOOKMARKS_FOLDER, DONE_BUTTON, BACK_BUTTON, BACK_BUTTON_iOS18, BOOKMARK_BACK_BUTTON,
                           OPEN_IN_NEW_TAB_OPTION, OPEN_IN_PRIVATE_TAB_OPTION, EDIT_BOOKMARK_OPTION,
                           ADD_TO_SHORTCUTS_OPTION, REMOVE_BOOKMARK_OPTION, SHARE_OPTION, DELETE_FOLDER_OPTION,
                           SEGMENTED_CONTROL] }
}
