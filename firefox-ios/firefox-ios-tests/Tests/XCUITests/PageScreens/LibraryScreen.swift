// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

/// The Library panels, in the order of the segmented control.
enum LibrarySegment: Int {
    case bookmarks, history, downloads, readingList
}

@MainActor
final class LibraryScreen {
    private let app: XCUIApplication
    private let sel: LibrarySelectorsSet

    init(app: XCUIApplication, selectors: LibrarySelectorsSet = LibrarySelectors()) {
        self.app = app
        self.sel = selectors
    }

    private var editButton: XCUIElement { sel.EDIT_BUTTON.element(in: app) }
    private var doneButton: XCUIElement { sel.DONE_BUTTON.element(in: app) }
    private var bottmLeftButton: XCUIElement { sel.BOTTOM_LEFT_BUTTON.element(in: app) }
    private var bottomSearchButton: XCUIElement { sel.BOTTOM_SEARCH_BUTTON.element(in: app) }
    private var titleTextField: XCUIElement { sel.TITLE_TEXT_FIELD.element(in: app) }
    private var saveButton: XCUIElement { sel.SAVE_BUTTON.element(in: app) }
    private var bookmarkFolderCell: XCUIElement { sel.BOOKMARKS_FOLDER.element(in: app) }
    private var deleteButton: XCUIElement { sel.DELETE_BUTTON.element(in: app) }
    private var backButton: XCUIElement { sel.BACK_BUTTON.element(in: app) }
    private var backButtoniOS18: XCUIElement { sel.BACK_BUTTON_iOS18.element(in: app) }
    private var generalBackButton: XCUIElement { sel.GENERAL_BACK_BUTTON.element(in: app) }
    private var bookmarksNavigationBar: XCUIElement { sel.BOOKMARK_BACK_BUTTON.element(in: app) }

    func assertBookmarkExists(named name: String, timeout: TimeInterval = TIMEOUT_LONG) {
        let bookmarksTable = sel.BOOKMARKS_LIST.element(in: app)

        // Wait for the table and the specific bookmark to exist.
        BaseTestCase().waitForElementsToExist([
            bookmarksTable,
            bookmarksTable.staticTexts[name]
        ], timeout: timeout)
    }

    func selectPanel(_ panel: LibrarySegment) {
        let segmentedControl = sel.SEGMENTED_CONTROL.element(in: app)
        BaseTestCase().mozWaitForElementToExist(segmentedControl)
        segmentedControl.buttons.element(boundBy: panel.rawValue).waitAndTap()
    }

    func assertPanelDisplayed(_ panel: LibrarySegment) {
        let table = switch panel {
        case .bookmarks: sel.BOOKMARKS_LIST.element(in: app)
        case .history: HistorySelectors().HISTORY_TABLE.element(in: app)
        case .downloads: DownloadsSelectors().DOWNLOADS_TABLE.element(in: app)
        case .readingList: ReadingListSelectors().READING_TABLE.element(in: app)
        }
        BaseTestCase().mozWaitForElementToExist(table)
    }

    func assertBookmarkList() {
        let bookmarksTable = sel.BOOKMARKS_LIST.element(in: app)
        BaseTestCase().mozWaitForElementToExist(bookmarksTable)
    }

    func bookmarkListExists(timeout: TimeInterval = TIMEOUT) -> Bool {
        let bookmarksTable = sel.BOOKMARKS_LIST.element(in: app)
        return BaseTestCase().mozWaitForElementToExist(bookmarksTable, timeout: timeout, failOnTimeout: false)
    }

    func assertBookmarkListCount(numberOfEntries: Int) {
        let bookmarksTable = sel.BOOKMARKS_LIST.element(in: app)
        XCTAssertEqual(bookmarksTable.cells.count, numberOfEntries)
    }

    /// Counts the cells from a single snapshot, avoiding slow per-cell queries on large lists.
    func assertBookmarkListSnapshotCellCount(_ expected: Int) {
        // firstMatch avoids traversing the entire { Window, Window } element tree
        let bookmarksTable = sel.BOOKMARKS_LIST.element(in: app).firstMatch
        BaseTestCase().mozWaitForElementToExist(bookmarksTable)
        do {
            let cells = try bookmarksTable.snapshot().children.filter { $0.elementType == .cell }
            XCTAssertEqual(cells.count, expected, "There should be \(expected) entries in the bookmarks list")
        } catch {
            XCTFail("Failed to take snapshot: \(error)")
        }
    }

    func swipeBookmarkListEntry(entryName: String) {
        let bookmarksTable = sel.BOOKMARKS_LIST.element(in: app)
        bookmarksTable.cells.staticTexts[entryName].swipeLeft()
    }

    func tapDeleteBookmarkButton() {
        deleteButton.waitAndTap()
    }

    func swipeAndDeleteBookmark(entryName: String) {
        swipeBookmarkListEntry(entryName: entryName)
        tapDeleteBookmarkButton()
    }

    func assertEmptyStateSignInButtonExists() {
        BaseTestCase().mozWaitForElementToExist(sel.SIGN_IN_BUTTON.element(in: app))
    }

    func assertBookmarkListLabel(label: String) {
        let bookmarksTable = sel.BOOKMARKS_LIST.element(in: app)
        XCTAssertEqual(bookmarksTable.label, "Empty list")
    }

    func assertBookmarkEmptyStateTextExists(shouldExist: Bool = true) {
        if shouldExist {
            BaseTestCase().mozWaitForElementToExist(sel.BOOKMARK_EMPTY_STATE.element(in: app))
        } else {
            BaseTestCase().mozWaitForElementToNotExist(sel.BOOKMARK_EMPTY_STATE.element(in: app))
        }
    }

    func assertIdenticalFoldersNamesCreated(identifier: String, nrOfFolders: Int) {
        let elements = app.staticTexts.matching(identifier: identifier)
        XCTAssertEqual(elements.count, nrOfFolders, "Expected \(nrOfFolders) identical folder names")
    }

    func tapSaveButton() {
        saveButton.waitAndTap()
    }

    func tapEditButton() {
        editButton.firstMatch.waitAndTap()
    }

    func tapDoneButton() {
        doneButton.firstMatch.waitAndTap()
    }

    func tapBottomLeftButton() {
        bottmLeftButton.waitAndTap()
    }

    func tapBottomSearchButton() {
        bottomSearchButton.waitAndTap()
    }

    func tapBookmarksNavigationBar() {
        bookmarksNavigationBar.waitAndTap()
    }

    func searchInBookmarksPanel(text: String) {
        let searchField = app.searchFields.firstMatch
        BaseTestCase().mozWaitForElementToExist(searchField)
        searchField.waitAndTap()
        searchField.typeText(text)
    }

    func closeBookmarksSearch() {
        app.buttons["Clear text"].waitAndTap()
    }

    func longPressBookmarkInList(name: String) {
        let cell = app.tables.cells.staticTexts[name]
        cell.pressWithRetry(duration: 1.5, element: sel.OPEN_IN_NEW_TAB_OPTION.element(in: app))
    }

    func tapOpenInNewTabOption() {
        selectContextMenuOption(sel.OPEN_IN_NEW_TAB_OPTION)
    }

    func tapOpenInPrivateTabOption() {
        selectContextMenuOption(sel.OPEN_IN_PRIVATE_TAB_OPTION)
    }

    func tapRemoveBookmarkOption() {
        selectContextMenuOption(sel.REMOVE_BOOKMARK_OPTION)
    }

    func tapDeleteFolderOption() {
        selectContextMenuOption(sel.DELETE_FOLDER_OPTION)
    }

    func tapShareOption() {
        selectContextMenuOption(sel.SHARE_OPTION)
    }

    func tapBookmarkDisclosureButton(at index: Int = 0) {
        let id = "\(AccessibilityIdentifiers.LibraryPanels.BookmarksPanel.bookmarksCell)_\(index)" +
                 AccessibilityIdentifiers.LibraryPanels.BookmarksPanel.bookmarksCellDisclosureButton
        app.buttons[id].waitAndTap()
    }

    func assertBookmarkContextMenuOptionsExist() {
        BaseTestCase().waitForElementsToExist([
            sel.OPEN_IN_NEW_TAB_OPTION.element(in: app),
            sel.OPEN_IN_PRIVATE_TAB_OPTION.element(in: app),
            sel.EDIT_BOOKMARK_OPTION.element(in: app),
            sel.ADD_TO_SHORTCUTS_OPTION.element(in: app),
            sel.REMOVE_BOOKMARK_OPTION.element(in: app),
            sel.SHARE_OPTION.element(in: app)
        ])
    }

    func assertEditButtonExists() {
        BaseTestCase().mozWaitForElementToExist(editButton)
    }

    func assertNewFolderButtonExists(shouldExists: Bool = true) {
        if shouldExists {
            BaseTestCase().mozWaitForElementToExist(bottmLeftButton)
        } else {
            BaseTestCase().mozWaitForElementToNotExist(bottmLeftButton)
        }
    }

    func assertBottomSearchButtonExists(shouldExist: Bool = true) {
        if shouldExist {
            BaseTestCase().mozWaitForElementToExist(bottomSearchButton)
        } else {
            BaseTestCase().mozWaitForElementToNotExist(bottomSearchButton)
        }
    }

    func addFreshNewFolder(text: String) {
        // This function adds a new first folder in the bookmark list
        tapEditButton()
        tapBottomLeftButton()
        titleTextField.typeText(text)
        // Folder structure contains only the "Bookmarks" folder
        BaseTestCase().mozWaitForElementToExist(bookmarkFolderCell)
        XCTAssertEqual(app.tables.cells.staticTexts.element(boundBy: 0).label,
                       "Bookmarks",
                       "The first folder should be the default Bookmarks folder")
        XCTAssertEqual(app.tables.cells.staticTexts.count, 1, "Folder structure should contain only the Bookmarks folder")
        tapSaveButton()
    }

    func addNewFolder(text: String) {
        titleTextField.typeText(text)
        tapSaveButton()
    }

    func assertNewFreshFolderCreated(folderName: String) {
        // The new folder is created, and the user is returned to the main Bookmarks view in Edit mode
        BaseTestCase().mozWaitForElementToExist(doneButton)
        BaseTestCase().mozWaitForElementToExist(bottmLeftButton)
        BaseTestCase().mozWaitForElementToExist(app.staticTexts[folderName])
    }

    func assertFolderNameDisplayedOnSingleLine(folderName: String) {
        let bookmarksTable = sel.BOOKMARKS_LIST.element(in: app)
        BaseTestCase().mozWaitForElementToExist(bookmarksTable)
        let folderLabel = bookmarksTable.staticTexts[folderName]
        BaseTestCase().mozWaitForElementToExist(folderLabel)
        // A truncated label fits within one line of system body text (~20pt). A 2-line wrap
        // would roughly double the rendered height, so this bound catches multi-line display.
        let singleLineMaxHeight: CGFloat = 30
        XCTAssertLessThanOrEqual(
            folderLabel.frame.height,
            singleLineMaxHeight,
            "Folder label height (\(folderLabel.frame.height)) exceeds single-line bound " +
            "(\(singleLineMaxHeight)); name was not trimmed to a single line"
        )
    }

    func tapOnFolder(folderName: String) {
        app.staticTexts[folderName].waitAndTap()
    }

    func assertSavedFolder(folderName: String) {
        BaseTestCase().mozWaitForElementToExist(app.staticTexts[folderName])
    }

    func assertSelectedFolderOpens(folderName: String) {
        BaseTestCase().mozWaitForElementToExist(app.navigationBars[folderName])
    }

    func swipeBackFromFolder(folderName: String) {
        let folderNavigationBar = app.navigationBars[folderName]
        BaseTestCase().mozWaitForElementToExist(folderNavigationBar)
        // On iPad the panel is presented as a sheet, so the drag is anchored to the panel's own
        // frame: window relative coordinates start outside of it and the gesture never registers.
        let panelOrigin = folderNavigationBar.coordinate(withNormalizedOffset: .zero)
        let dragHeight = folderNavigationBar.frame.height * 2
        let swipeStart = panelOrigin.withOffset(CGVector(dx: 1, dy: dragHeight))
        let swipeEnd = panelOrigin.withOffset(CGVector(dx: folderNavigationBar.frame.width * 0.9, dy: dragHeight))
        // A slow drag held before lift-off gives the pop transition enough movement events to commit,
        // a plain press-and-drag delivers one jump that UIKit cancels.
        swipeStart.press(forDuration: 0.05,
                         thenDragTo: swipeEnd,
                         withVelocity: .slow,
                         thenHoldForDuration: 0.2)
    }

    func assertReturnedToBookmarksRoot(fromFolder folderName: String) {
        BaseTestCase().mozWaitForElementToExist(app.navigationBars["Bookmarks"])
        XCTAssertFalse(app.navigationBars[folderName].exists)
    }

    func deleteFolder(folderName: String) {
        if #available(iOS 17, *) {
            app.tables.cells.buttons["Remove \(folderName)"].waitAndTap()
        } else {
            app.tables.cells.buttons["Delete \(folderName)"].waitAndTap()
        }
        deleteButton.waitAndTap()
    }

    func assertNewFolderScreen() {
        BaseTestCase().mozWaitForElementToExist(app.navigationBars["New Folder"])
    }

    func assertParentFolder(parentFolderName: String) {
        BaseTestCase().mozWaitForElementToExist(bookmarkFolderCell)
        BaseTestCase().mozWaitForElementToExist(app.staticTexts[parentFolderName])
    }

    func tapBackButton(isInsideFolder: Bool = false) {
        if #available(iOS 26, *) {
            backButton.waitAndTap()
        } else {
            if !isInsideFolder {
                backButtoniOS18.firstMatch.waitAndTap()
            } else {
                generalBackButton.waitAndTap()
            }
        }
    }

    func longPressFirstItemInList(expecting option: Selector) {
        app.tables.staticTexts.element(boundBy: 0).pressWithRetry(duration: 1.5, element: option.element(in: app))
    }

    func longPressFirstItemAndTapRemoveBookmark() {
        longPressFirstItemInList(expecting: sel.REMOVE_BOOKMARK_OPTION)
        tapRemoveBookmarkOption()
    }

    func longPressFirstItemAndTapDeleteFolder() {
        longPressFirstItemInList(expecting: sel.DELETE_FOLDER_OPTION)
        tapDeleteFolderOption()
    }

    private func selectContextMenuOption(_ selector: Selector) {
        let button = selector.element(in: app)
        button.waitAndTap()
        BaseTestCase().mozWaitForElementToNotExist(button)
    }
}
