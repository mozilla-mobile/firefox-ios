// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class HistoryScreen {
    private let app: XCUIApplication
    private let sel: HistorySelectorsSet

    init(app: XCUIApplication, selectors: HistorySelectorsSet = HistorySelectors()) {
        self.app = app
        self.sel = selectors
    }

    private var historyEntryExample: XCUIElement { sel.HISTORY_ENTRY_EXAMPLE.element(in: app) }

    func waitForExampleEntry() {
        BaseTestCase().mozWaitForElementToExist(historyEntryExample)
    }

    func swipeLeftOnExampleEntry() {
        BaseTestCase().mozWaitForElementToExist(historyEntryExample)
        historyEntryExample.firstMatch.swipeLeft()
    }

    func longPressMozillaEntry() {
        let entry = sel.HISTORY_ENTRY_MOZILLA.element(in: app)
        BaseTestCase().mozWaitForElementToExist(entry)
        entry.press(forDuration: 1.0)
    }

    func tapDeleteButton() {
        let delete = sel.DELETE_BUTTON.element(in: app)
        BaseTestCase().mozWaitForElementToExist(delete)
        delete.waitAndTap()
    }

    func tapShareOption() {
        selectContextMenuOption(sel.SHARE_OPTION)
    }

    func tapRecentlyClosedOpenInNewTabOption() {
        selectContextMenuOption(sel.RECENTLY_CLOSED_OPEN_IN_NEW_TAB_OPTION)
    }

    func tapRecentlyClosedOpenInPrivateTabOption() {
        selectContextMenuOption(sel.RECENTLY_CLOSED_OPEN_IN_PRIVATE_TAB_OPTION)
    }

    func assertRecentlyClosedContextMenuOptionsExist() {
        BaseTestCase().waitForElementsToExist([
            sel.RECENTLY_CLOSED_OPEN_IN_NEW_TAB_OPTION.element(in: app),
            sel.RECENTLY_CLOSED_OPEN_IN_PRIVATE_TAB_OPTION.element(in: app)
        ])
    }

    func assertExampleEntryRemoved() {
        BaseTestCase().mozWaitForElementToNotExist(historyEntryExample)
    }

    /// Counts the table's children from a single snapshot, avoiding slow per-element queries.
    func assertHistoryListSnapshotChildCount(_ expected: Int) {
        let historyTable = sel.HISTORY_TABLE.element(in: app).firstMatch
        BaseTestCase().mozWaitForElementToExist(historyTable)
        do {
            let count = try historyTable.snapshot().children.count
            XCTAssertEqual(count, expected, "There should be \(expected) entries in the history list")
        } catch {
            XCTFail("Failed to take snapshot: \(error)")
        }
    }

    func assertEmptyMessageVisible() {
        BaseTestCase().mozWaitForElementToExist(sel.EMPTY_RECENTLY_CLOSED_MSG.element(in: app))
    }

    func tapOnClearRecentHistoryOption(optionSelected: String) {
        app.buttons[optionSelected].waitAndTap()
    }

    func waitForHistoryEntries(_ entries: [String]) {
        for entry in entries {
            let element = app.tables.cells.staticTexts
                .containing(NSPredicate(format: "label CONTAINS[c] %@", entry))
                .firstMatch
            BaseTestCase().mozWaitForElementToExist(element)
        }
    }

    func waitForHistoryEntriesNotExist(_ entries: [String]) {
        for entry in entries {
            let element = app.tables.cells.staticTexts[entry]
            BaseTestCase().mozWaitForElementToNotExist(element)
        }
    }

    func waitForStaticText(_ label: String, shouldExist: Bool, timeout: TimeInterval = TIMEOUT) {
        let element = app.staticTexts[label]
        if shouldExist {
            BaseTestCase().mozWaitForElementToExist(element, timeout: timeout)
        } else {
            BaseTestCase().mozWaitForElementToNotExist(element, timeout: timeout)
        }
    }

    private func selectContextMenuOption(_ selector: Selector) {
        let button = selector.element(in: app)
        button.waitAndTap()
        BaseTestCase().mozWaitForElementToNotExist(button)
    }
}
