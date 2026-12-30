// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@MainActor
final class PrintScreen {
    private let app: XCUIApplication
    private let sel: PrintSelectorsSet

    init(app: XCUIApplication, selectors: PrintSelectorsSet = PrintSelectors()) {
        self.app = app
        self.sel = selectors
    }

    func assertPrintOptionsDisplayed() {
        let elements = [sel.OPTIONS_NAVIGATION_BAR, sel.PAGE_PREVIEW] + sel.OPTIONS
        BaseTestCase().waitForElementsToExist(elements.map { $0.element(in: app) })
    }

    func closePrintOptions() {
        sel.CLOSE_BUTTON.element(in: app).waitAndTap()
    }
}
