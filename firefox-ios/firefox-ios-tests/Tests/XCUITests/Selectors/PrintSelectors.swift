// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

/// Selectors for the system print options sheet, whose labels differ between iOS versions.
protocol PrintSelectorsSet {
    var OPTIONS_NAVIGATION_BAR: Selector { get }
    var CLOSE_BUTTON: Selector { get }
    var PAGE_PREVIEW: Selector { get }
    var OPTIONS: [Selector] { get }
    var all: [Selector] { get }
}

struct PrintSelectors: PrintSelectorsSet {
    private enum IDs {
        static let pagePreview = "Page 1 of 1"

        static var navigationBarTitle: String {
            if #available(iOS 17, *) { return "Options" }
            return "Print Options"
        }

        static var closeButton: String {
            if #available(iOS 27, *) { return "Cancel" }
            if #available(iOS 26, *) { return "Close" }
            return "Cancel"
        }

        static var options: [String] {
            if #available(iOS 26, *) {
                return ["Printer", "Copies", "Paper Size", "US Letter", "Orientation", "Portrait", "Scaling", "Layout"]
            }
            if #available(iOS 16, *) {
                return ["Printer", "Copies", "Paper Size", "Letter", "Orientation", "Portrait", "Scaling", "Layout"]
            }
            return ["Printer", "1 Copy", "Paper Size", "Orientation"]
        }
    }

    let OPTIONS_NAVIGATION_BAR = Selector.navigationBarByIdOrLabel(
        IDs.navigationBarTitle,
        description: "Navigation bar of the print options sheet",
        groups: ["print"]
    )

    let CLOSE_BUTTON = Selector.buttonInNavigationBarByLabel(
        IDs.closeButton,
        description: "Button that closes the print options sheet",
        groups: ["print"]
    )

    let PAGE_PREVIEW = Selector.cellByLabel(
        IDs.pagePreview,
        description: "Preview of the single printed page",
        groups: ["print"]
    )

    let OPTIONS = IDs.options.map {
        Selector.staticTextInTablesByLabel($0, description: "\($0) row in the print options", groups: ["print"])
    }

    var all: [Selector] { [OPTIONS_NAVIGATION_BAR, CLOSE_BUTTON, PAGE_PREVIEW] + OPTIONS }
}
