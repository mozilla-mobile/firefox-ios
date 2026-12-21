/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import XCTest

class CopyPasteTest: BaseTestCase {
    // https://mozilla.testrail.io/index.php?/cases/view/395745
    func testCopyMenuItem() {
        let urlBarTextField = app.textFields["URLBar.urlText"]
        loadWebPage("https://www.example.com")
        waitForWebPageLoad()

        // Must offset textfield press to support 5S.
        urlBarTextField.press(forDuration: 2)
        waitForExistence(app.menuItems["Copy"])
        app.menuItems["Copy"].tap()
        waitForNoExistence(app.menuItems["Copy"])

        loadWebPage("mozilla.org")
        waitForWebPageLoad()
        urlBarTextField.press(forDuration: 2)
        waitForExistence(app.menuItems.firstMatch)
        waitForHittable(app.menuItems["Paste & Go"])
        app.menuItems["Paste & Go"].tap()

        waitForWebPageLoad()
        guard let text = urlBarTextField.value as? String else {
            XCTFail()
            return
        }

        XCTAssert(text == "example.com")
    }

    // Smoketest
    // https://mozilla.testrail.io/index.php?/cases/view/2609148
    // Test the clipboard contents are displayed/updated properly
    func testClipboard() throws {
        let app = XCUIApplication()

        // Inject a string into clipboard
        let clipboardString = "Hello world"
        UIPasteboard.general.string = clipboardString

        // Enter 'mozilla' on the search field
        let searchOrEnterAddressTextField = app.textFields["URLBar.urlText"]
        searchOrEnterAddressTextField.typeText("mozilla")

        // Check clipboard suggestion is shown
        waitForValueContains(searchOrEnterAddressTextField, value: "mozilla.org/")
        waitForExistence(app.buttons["Search for mozilla"])
        waitForHittable(app.buttons["Search for mozilla"])
        app.typeText("\n")

        // Check the correct site is reached
        waitForValueContains(searchOrEnterAddressTextField, value: "mozilla")
        waitForWebPageLoad()

        // Tap URL field, check for paste & go menu
        if iPad() {
            if #unavailable(iOS 17) {
                throw XCTSkip("Intermittent failures on iOS 15 and 16")
            } else {
                searchOrEnterAddressTextField.tap()
                sleep(1)
            }
        }
        searchOrEnterAddressTextField.tap()
        waitForExistence(app.keyboards.keys.element(at: 0))

        // Copy URL into clipboard
        // On iOS 27 the edit menu's ">" button is "Next Page"; "Forward" would match the
        // browser toolbar button hidden behind the keyboard.
        let editMenuElement: XCUIElement
        if #unavailable(iOS 16) {
            editMenuElement = app.menuItems["show.next.items.menu.button"].firstMatch
        } else if #available(iOS 27, *) {
            editMenuElement = iPad() ? app.buttons["Next Page"] : app.menuItems["Copy"]
        } else {
            editMenuElement = app.buttons["Forward"].firstMatch
        }
        tapUntilEditMenuShows(searchOrEnterAddressTextField, menuElement: editMenuElement)
        if iPad(), #available(iOS 27, *) {
            app.buttons["Next Page"].tap()
            XCTAssertTrue(app.buttons["Copy"].isEnabled)
            app.buttons["Copy"].tap()
        } else if iPad(), #available(iOS 26, *) {
            app.buttons["Forward"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Copy"].isEnabled)
            app.buttons["Copy"].tap()
        } else {
            XCTAssertTrue(app.menuItems["Copy"].isEnabled)
            app.menuItems["Copy"].tap()
        }

        // Clear and start typing on the URL field again, verify the clipboard suggestion changes
        // If it's a URL, do not prefix "Search For"
        // Note: I can't click through "XCUITest-Runner would like to paste from Firefox Focus"
        // system dialog.
        app.buttons["icon clear"].tap()
        // searchOrEnterAddressTextField.typeText("mozilla")
        // waitForExistence(app.buttons["Search for mozilla"])
        // XCTAssertTrue(app.buttons[UIPasteboard.general.string!].isEnabled)
    }

    /// Taps the focused `field` until its edit menu shows `menuElement`. A tap can collapse the
    /// selection instead, leaving a menu without Copy, so "Select All" restores it.
    private func tapUntilEditMenuShows(_ field: XCUIElement, menuElement: XCUIElement, attempts: Int = 3) {
        let hittable = NSPredicate(format: "isHittable == true")
        let selectAll = app.menuItems["Select All"]
        for _ in 0..<attempts {
            field.tap()
            let expectation = XCTNSPredicateExpectation(predicate: hittable, object: menuElement)
            if XCTWaiter().wait(for: [expectation], timeout: 5) == .completed { return }
            if selectAll.isHittable {
                selectAll.tap()
                break
            }
        }
        waitForHittable(menuElement)
    }

    // Smoketest
    // https://mozilla.testrail.io/index.php?/cases/view/2609149
    // Test Paste & Go feature
    func testPastenGo() {
        // Inject a string into clipboard
        let clipboard = "https://www.mozilla.org/en-US/"
        UIPasteboard.general.string = clipboard

        // Tap url bar to show context menu
        let searchOrEnterAddressTextField = app.textFields["URLBar.urlText"]
        waitForExistence(searchOrEnterAddressTextField, timeout: 30)
        searchOrEnterAddressTextField.tap()
        waitForExistence(app.menuItems["Paste"])
        XCTAssertTrue(app.menuItems["Paste & Go"].isEnabled)

        // Note: I can't click through "XCUITest-Runner would like to paste from Firefox Focus"
        // system dialog.
        /*

        // Select paste and go, and verify it goes to the correct place
        app.menuItems["Paste & Go"].tap()

        waitForExistence(app.textFields["URLBar.urlText"], timeout: 10)
        waitForWebPageLoad()
        // Check the correct site is reached
        waitForValueContains(searchOrEnterAddressTextField, value: "mozilla.org")
        app.buttons["URLBar.deleteButton"].firstMatch.tap()
        waitForExistence(app.staticTexts["Browsing history cleared"])

        clipboard = "1(*&)(*%@@$^%^12345)"
        UIPasteboard.general.string = clipboard
        waitForExistence(searchOrEnterAddressTextField, timeout: 3)
        searchOrEnterAddressTextField.tap()
        waitForExistence(app.menuItems["Paste"], timeout: 5)
        app.menuItems["Paste"].tap()
        waitForValueContains(app.textFields["URLBar.urlText"], value: "1(*&)(*%@@$^%^12345)")
        */
    }
}
