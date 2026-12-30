//
/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import XCTest

extension XCUIApplication {
    var settingsButton: XCUIElement {
        return self.collectionViews.cells.buttons["Settings"]
    }

    var findInPageButton: XCUIElement {
        return self.collectionViews.cells.buttons["Find in Page"]
    }

    var eraseButton: XCUIElement {
        return self.buttons["URLBar.deleteButton"]
    }

    var homeViewSettingsButton: XCUIElement {
        return self.buttons["HomeView.settingsButton"]
    }

    var searchSuggestionsOverlay: XCUIElement {
        return self.buttons["OverlayView.searchButton"]
    }

    var settingsViewControllerDoneButton: XCUIElement {
        return self.buttons["SettingsViewController.doneButton"]
    }

    var settingsDoneButton: XCUIElement {
        return self.buttons["SettingsViewController.doneButton"]
    }

    var urlTextField: XCUIElement {
        return self.textFields["URLBar.urlText"]
    }
}
