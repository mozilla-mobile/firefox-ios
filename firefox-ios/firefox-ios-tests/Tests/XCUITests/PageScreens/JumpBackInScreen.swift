// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class JumpBackInScreen {
    private let app: XCUIApplication
    private let sel: JumpBackInSelectorsSet

    init(app: XCUIApplication, selectors: JumpBackInSelectorsSet = JumpBackInSelectors()) {
        self.app = app
        self.sel = selectors
    }

    private var sectionTitle: XCUIElement { sel.SECTION_TITLE.element(in: app) }
    private var itemCells: XCUIElementQuery { sel.ITEM_CELL.query(in: app) }
    private var firstItemCell: XCUIElement { itemCells.firstMatch }

    func assertSectionExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(sectionTitle, timeout: timeout)
    }

    func assertSectionNotExists(timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToNotExist(sectionTitle, timeout: timeout)
    }

    func longPressFirstItem(duration: TimeInterval = 2, timeout: TimeInterval = TIMEOUT) {
        BaseTestCase().mozWaitForElementToExist(firstItemCell, timeout: timeout)
        firstItemCell.press(forDuration: duration)
        // Long-press intermittently fails to open the menu on iPad; re-press (not tap) until it
        // appears. No extra press happens when the first one succeeds.
        let menuOption = sel.OPEN_IN_NEW_TAB.element(in: app)
        var attempts = 3
        while !menuOption.mozWaitForElementToExist(timeout: TIMEOUT, failOnTimeout: false) && attempts > 0 {
            firstItemCell.press(forDuration: duration)
            attempts -= 1
        }
    }

    func assertContextMenuExists() {
        BaseTestCase().waitForElementsToExist(
            [
                sel.OPEN_IN_NEW_TAB.element(in: app),
                sel.OPEN_IN_PRIVATE_TAB.element(in: app),
                sel.BOOKMARK.element(in: app),
                sel.SHARE.element(in: app)
            ]
        )
    }
}
