// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common

@MainActor
final class TabTrayScreen {
    private let app: XCUIApplication
    private let sel: TabTraySelectorsSet
    private let browserSel: BrowserSelectorsSet

    init(
        app: XCUIApplication,
        selectors: TabTraySelectorsSet = TabTraySelectors(),
        browserSelectors: BrowserSelectorsSet = BrowserSelectors()
    ) {
        self.app = app
        self.sel = selectors
        self.browserSel = browserSelectors
    }

    private var trayContainer: XCUIElement { sel.TABSTRAY_CONTAINER.element(in: app) }
    private var collectionView: XCUIElement { sel.COLLECTION_VIEW.element(in: app) }
    private var newTabButton: XCUIElement { sel.NEW_TAB_BUTTON.element(in: app)}

    func assertFirstCellVisible(timeout: TimeInterval = TIMEOUT) {
        let firstCell = collectionView.cells.element(boundBy: 0)
        BaseTestCase().mozWaitForElementToExist(firstCell, timeout: timeout)
    }

    private func findCell(named name: String) -> XCUIElement {
        let cv = trayContainer.collectionViews.element
        let predicate = NSPredicate(format: "label == %@ OR staticTexts.label == %@ OR links.label == %@", name, name, name)
        return cv.cells.containing(predicate).firstMatch
    }

    // A tab cell is a single accessibility element whose label may be decorated with the
    // "Currently selected tab" suffix (e.g. "Wikipedia. Currently selected tab"), so the
    // selected tab can't be matched by the exact `cells[name]` subscript. Match the bare
    // title or any label that begins with it.
    private func cell(named name: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, "\(name).")
        return collectionView.cells.matching(predicate).firstMatch
    }

    func assertCellExists(named name: String, timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(cell(named: name), timeout: timeout)
    }

    func tapOnCell(named name: String, timeout: TimeInterval = TIMEOUT) {
        let cell = cell(named: name)
        BaseTestCase().mozWaitForElementToExist(cell, timeout: timeout)
        cell.waitAndTap()
    }

    func assertTabCount(_ expected: Int, file: StaticString = #filePath, line: UInt = #line) {
        let cells = collectionView.cells
        // The tab tray may still be populating after the first cell appears, so wait until the
        // expected cell is rendered (bounded by TIMEOUT) before asserting. failOnTimeout is false
        // so the XCTAssertEqual below produces the single, descriptive failure.
        BaseTestCase().mozWaitForElementToExist(cells.element(boundBy: expected - 1), failOnTimeout: false)
        XCTAssertEqual(cells.count, expected, "The number of tabs is not correct", file: file, line: line)
    }

    /// Waits until the private panel has finished paging in, so its empty view is fully on screen.
    func waitForEmptyPrivateModeOpened(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitElementHittable(element: sel.PRIVATE_EMPTY_STATE_TITLE.element(in: app), timeout: timeout)
    }

    func assertNoPrivateTabs(file: StaticString = #filePath, line: UInt = #line) {
        // The empty view replaces the collection view, so it is the positive signal the tray is empty
        BaseTestCase().mozWaitForElementToExist(sel.PRIVATE_EMPTY_STATE_TITLE.element(in: app))
        XCTAssertEqual(collectionView.cells.count, 0, "Expected the private tab tray to be empty", file: file, line: line)
    }

    func assertiPhoneTabCount(_ expected: Int, file: StaticString = #filePath, line: UInt = #line) {
        let iPhoneTabTray = sel.IPHONE_TAB_TRAY_COLLECTION_VIEW.element(in: app)
        BaseTestCase().mozWaitForElementToExist(iPhoneTabTray.cells.firstMatch)
        XCTAssertEqual(
            iPhoneTabTray.cells.count,
            expected,
            "The number of tabs is not correct on iPhone",
            file: file,
            line: line
        )
    }

    func assertTabCellVisibleAndHasCorrectLabel(index: Int, urlLabel: String, selectedTab: String) {
        let tabSelector = sel.tabCellWithIndex(index, urlLabel, selectedTab)
        let tabCell = tabSelector.element(in: app)

        BaseTestCase().mozWaitForElementToExist(tabCell)

        let expectedLabel = "\(urlLabel). \(selectedTab)"
        XCTAssertEqual(tabCell.label, expectedLabel, "The tab cell label is incorrect.")
    }

    func createTabGroup(named name: String) {
        sel.GROUPS_MENU.element(in: app).waitAndTap()
        sel.NEW_GROUP_BUTTON.element(in: app).waitAndTap()
        let field = sel.GROUP_NAME_FIELD.element(in: app)
        field.waitAndTap()
        field.typeText(name)
        sel.SAVE_GROUP_BUTTON.element(in: app).waitAndTap()
        BaseTestCase().mozWaitForElementToNotExist(field)
    }

    func tapOnNewTabButton() {
        newTabButton.waitAndTap()
    }

    func switchToPrivateMode() {
        let privateModeButton: XCUIElement
        if BaseTestCase().iPad() {
            privateModeButton = app.navigationBars.segmentedControls.buttons.element(boundBy: 1)
        } else {
            privateModeButton = app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)0"]
        }
        BaseTestCase().mozWaitForElementToExist(privateModeButton)
        privateModeButton.waitAndTap()
        waitForPanelTransitionToEnd()
    }

    /// While the panels page across, both panels' collection views share the same id, so their cells
    /// are counted together. Waits until only the destination panel is left.
    private func waitForPanelTransitionToEnd(timeout: TimeInterval = TIMEOUT) {
        let outgoingPanel = sel.COLLECTION_VIEW.query(in: app).element(boundBy: 1)
        BaseTestCase().mozWaitForElementToNotExist(outgoingPanel, timeout: timeout, failOnTimeout: false)
    }

    func assertNewTabButtonExist() {
        BaseTestCase().mozWaitForElementToExist(newTabButton)
    }

    // Verifies the three controls the Tab Tray should always offer: new tab, close all tabs,
    // and switch to private browsing.
    func assertTabTrayControlsExist() {
        BaseTestCase().mozWaitForElementToExist(newTabButton)
        BaseTestCase().mozWaitForElementToExist(sel.CLOSE_ALL_TABS_BUTTON.element(in: app))

        let privateModeButton = BaseTestCase().iPad()
            ? app.navigationBars.segmentedControls.buttons.element(boundBy: 1)
            : app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)0"]
        BaseTestCase().mozWaitForElementToExist(privateModeButton)
    }

    func swipeToCloseFirstTab() {
        guard let collectionView = getVisibleCollectionView() else {
            XCTFail("Neither Top Tabs nor Tab Tray collection view is present")
            return
        }
        collectionView.cells.element(boundBy: 0).swipeLeft()
    }

    func swipeToCloseTab(named name: String) {
        let tabCell = cell(named: name)
        BaseTestCase().mozWaitForElementToExist(tabCell)
        tabCell.swipeLeft()
    }

    func switchToPrivateBrowsing(timeout: TimeInterval = TIMEOUT) {
        let privateModeButton: XCUIElement
        if BaseTestCase().iPad() {
            privateModeButton = app.navigationBars.segmentedControls.buttons.element(boundBy: 1)
        } else {
            privateModeButton = app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)\(0)"]
        }

        BaseTestCase().mozWaitForElementToExist(privateModeButton, timeout: timeout)
        privateModeButton.waitAndTap()
    }

    func switchToRegularBrowsing(timeout: TimeInterval = TIMEOUT) {
        let regularModeButton: XCUIElement
        if BaseTestCase().iPad() {
            regularModeButton = app.navigationBars.segmentedControls.buttons.element(boundBy: 0)
        } else {
            regularModeButton = app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)\(1)"]
        }

        BaseTestCase().mozWaitForElementToExist(regularModeButton, timeout: timeout)
        regularModeButton.waitAndTap()
    }

    func tapDoneButton() {
        sel.DONE_BUTTON.element(in: app).waitAndTap()
    }

    func tapTabAtIndex(index: Int) {
        let tabSelector = sel.tabCellAtIndex(index: index)
        let tabCell = tabSelector.element(in: app)

        tabCell.waitAndTap()
    }

    func assertTabButtonEnabled(at index: Int) {
        let tabButton = sel.tabSelectorButton(at: index).element(in: app)
        BaseTestCase().mozWaitForElementToExist(tabButton)
        XCTAssertTrue(tabButton.isEnabled, "Tab button at index \(index) should be enabled")
    }

    func closeAllTabs() {
        sel.CLOSE_ALL_TABS_BUTTON.element(in: app).waitAndTap()
        sel.CONFIRM_CLOSE_ALL_TABS_BUTTON.element(in: app).waitAndTap()
    }

    func getVisibleCollectionView() -> XCUIElement? {
        let topTabs = browserSel.TOPTABS_COLLECTIONVIEW.element(in: app)
        let tabTray = sel.COLLECTION_VIEW.element(in: app)

        if topTabs.exists { return topTabs }
        if tabTray.exists { return tabTray }
        return nil
    }

    func waitForTabCells(file: StaticString = #filePath, line: UInt = #line) {
        guard let collectionView = getVisibleCollectionView() else {
            XCTFail("Neither Top Tabs nor Tab Tray collection view is present", file: file, line: line)
            return
        }

        BaseTestCase().waitForElementsToExist(
            [
                collectionView.cells.element(
                    boundBy: 0
                ),
                collectionView.cells.element(
                    boundBy: 1
                )
            ]
        )
    }

    func getTabLabel(at index: Int) -> String? {
        guard let collectionView = getVisibleCollectionView() else {
            XCTFail("Neither Top Tabs nor Tab Tray collection view is present")
            return nil
        }
        return collectionView.cells.element(boundBy: index).label
    }

    func assertTabsOrder(
            firstTab: String,
            secondTab: String,
            afterDragAndDrop: Bool = false,
            file: StaticString = #filePath,
            line: UInt = #line
        ) {
            guard let collectionView = getVisibleCollectionView() else {
                XCTFail("Neither Top Tabs nor Tab Tray collection view is present", file: file, line: line)
                return
            }

            let cells = [
                collectionView.cells.element(boundBy: 0),
                collectionView.cells.element(boundBy: 1)
            ]
            BaseTestCase().waitForElementsToExist(cells)

            if afterDragAndDrop {
                waitForTabCells()
            }
            let firstTabLabel = cells[0].label
            let secondTabLabel = cells[1].label

            let context = afterDragAndDrop ? "after" : "before"
            XCTAssertEqual(firstTabLabel, firstTab, "First tab \(context) is not correct", file: file, line: line)
            XCTAssertEqual(secondTabLabel, secondTab, "Second tab \(context) is not correct", file: file, line: line)
        }

    /// Waits for each cell to carry its title, since a tab's label can lag behind its page load.
    func assertTabTitles(inOrder titles: [String], file: StaticString = #filePath, line: UInt = #line) {
        for (index, title) in titles.enumerated() {
            let tabCell = collectionView.cells.element(boundBy: index)
            let predicate = NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title).")
            let expectation = XCTNSPredicateExpectation(predicate: predicate, object: tabCell)
            let matched = XCTWaiter().wait(for: [expectation], timeout: TIMEOUT) == .completed
            let found = tabCell.exists ? tabCell.label : "no tab"
            XCTAssertTrue(matched, "Tab \(index) should be '\(title)', found '\(found)'", file: file, line: line)
        }
        assertTabCount(titles.count, file: file, line: line)
    }

    func dragTab(from fromTabName: String, to toTabName: String) {
        let fromCell = collectionView.cells[fromTabName].firstMatch
        let toCell = collectionView.cells[toTabName].firstMatch

        BaseTestCase().dragAndDrop(dragElement: fromCell, dropOnElement: toCell)
    }

    func waitForTab(named tabName: String) {
        let cell = app.collectionViews.cells[tabName]
        BaseTestCase().mozWaitForElementToExist(cell)
    }

    func longPressTabCellAtIndex(_ index: Int) {
        let tabCell = sel.tabCellAtIndex(index: index).element(in: app)
        BaseTestCase().mozWaitForElementToExist(tabCell)
        tabCell.press(forDuration: 2)
    }

    // The tab long-press (tab peek) context menu hosts its actions as buttons in a collection view.
    func assertContextMenuOptionsExist(timeout: TimeInterval = TIMEOUT) {
        for option in sel.contextMenuOptions {
            BaseTestCase().mozWaitForElementToExist(option.element(in: app), timeout: timeout)
        }
    }

    private func tapContextMenuOption(_ selector: Selector) {
        let optionButton = selector.element(in: app)
        BaseTestCase().mozWaitForElementToExist(optionButton)
        optionButton.waitAndTap()
    }

    func tapAddToBookmarksFromContextMenu() {
        tapContextMenuOption(sel.CONTEXT_MENU_ADD_TO_BOOKMARKS)
    }

    func tapCopyURLFromContextMenu() {
        tapContextMenuOption(sel.CONTEXT_MENU_COPY_URL)
    }

    func tapCloseTabFromContextMenu() {
        tapContextMenuOption(sel.CONTEXT_MENU_CLOSE_TAB)
    }

    func assertCellDoesNotExist(named name: String, timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToNotExist(cell(named: name), timeout: timeout)
    }

    private func allTabTitles() -> [String] {
        guard let collectionView = getVisibleCollectionView() else { return [] }
        return collectionView.cells.allElementsBoundByIndex.map { $0.label }
    }

    // A document tab is only renamed once its temporary download completes, so poll the titles
    // until the expected one shows up. Failures list every title seen, to ease debugging.
    func assertSomeTabTitleContains(
        _ substring: String,
        timeout: TimeInterval = TIMEOUT,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var titles: [String] = []
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            titles = allTabTitles()
            if titles.contains(where: { $0.contains(substring) }) { return }
        } while Date() < deadline

        XCTFail(
            "No tab is titled after \"\(substring)\". Titles found: \(titles)",
            file: file,
            line: line
        )
    }

    // Tab cell labels may carry a "Currently selected tab" suffix, so check every visible cell
    // for the substring instead of matching a whole label.
    func assertNoTabTitleContains(_ substring: String, file: StaticString = #filePath, line: UInt = #line) {
        for (index, title) in allTabTitles().enumerated() {
            XCTAssertFalse(
                title.contains(substring),
                "Tab at index \(index) is titled \"\(title)\", which should not contain \"\(substring)\"",
                file: file,
                line: line
            )
        }
    }

    func closeFirstTab() {
        if BaseTestCase().iPad() {
            app.cells.buttons[StandardImageIdentifiers.Large.cross].firstMatch.waitAndTap()
        } else {
            app.otherElements[AccessibilityIdentifiers.TabTray.tabsTray]
                .collectionViews.cells.element(boundBy: 0)
                .buttons[AccessibilityIdentifiers.TabTray.closeButton].waitAndTap()
        }
    }

    func closeTab(title: String, timeout: TimeInterval = TIMEOUT) {
        let closeButton: XCUIElement
        if BaseTestCase().iPad() {
            BaseTestCase().mozWaitForElementToExist(
                app.navigationBars.segmentedControls[AccessibilityIdentifiers.TabTray.navBarSegmentedControl],
                timeout: timeout
            )
            closeButton = cell(named: title).buttons[StandardImageIdentifiers.Large.cross]
        } else {
            BaseTestCase().mozWaitForElementToExist(
                app.otherElements[AccessibilityIdentifiers.TabTray.navBarSegmentedControl],
                timeout: timeout
            )
            closeButton = cell(named: title).buttons[AccessibilityIdentifiers.TabTray.closeButton]
        }

        BaseTestCase().mozWaitForElementToExist(closeButton, timeout: timeout)
        closeButton.waitAndTap()
    }

    func assertNoWebViewLeakDetected(timeout: TimeInterval = TIMEOUT) {
        let leakDetectionView = app.buttons[AccessibilityIdentifiers.Browser.WebView.automationTestLeakIndicator]
        BaseTestCase().mozWaitForElementToNotExist(leakDetectionView, timeout: timeout)
    }

    func assertNoTabLeakDetected(timeout: TimeInterval = TIMEOUT) {
        let leakDetectionView = app.buttons[AccessibilityIdentifiers.Browser.Tab.automationTestLeakIndicator]
        BaseTestCase().mozWaitForElementToNotExist(leakDetectionView, timeout: timeout)
    }
}
