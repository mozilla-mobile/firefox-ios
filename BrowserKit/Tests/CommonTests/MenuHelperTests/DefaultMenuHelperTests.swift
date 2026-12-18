// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit
import XCTest
@testable import Common

@MainActor
final class DefaultMenuHelperTests: XCTestCase {
    func testCommands_withAllModels_returnsCommandsInOrder() {
        let subject = createSubject(
            webViewModel: MenuHelperWebViewModel(searchTitle: "Search", findInPageTitle: "Find"),
            loginModel: MenuHelperLoginModel(revealPasswordTitle: "Reveal",
                                             hidePasswordTitle: "Hide",
                                             copyItemTitle: "Copy",
                                             openAndFillTitle: "Open & Fill"),
            urlBarModel: MenuHelperURLBarModel(pasteAndGoTitle: "Paste & Go")
        )

        let commands = subject.commands()

        XCTAssertEqual(commands.map(\.title), ["Search", "Find", "Open & Fill", "Reveal", "Hide", "Copy", "Paste & Go"])
        XCTAssertEqual(commands.map(\.action), [
            MenuHelperWebViewModel.selectorSearchWith,
            MenuHelperWebViewModel.selectorFindInPage,
            MenuHelperLoginModel.selectorOpenAndFill,
            MenuHelperLoginModel.selectorReveal,
            MenuHelperLoginModel.selectorHide,
            MenuHelperLoginModel.selectorCopy,
            MenuHelperURLBarModel.selectorPasteAndGo
        ])
    }

    func testCommands_withOnlyURLBarModel_returnsPasteAndGo() {
        let subject = createSubject(urlBarModel: MenuHelperURLBarModel(pasteAndGoTitle: "Paste & Go"))

        let commands = subject.commands()

        XCTAssertEqual(commands.map(\.action), [MenuHelperURLBarModel.selectorPasteAndGo])
    }

    func testCommands_withNoModels_returnsEmpty() {
        XCTAssertTrue(createSubject().commands().isEmpty)
    }

    private func createSubject(webViewModel: MenuHelperWebViewModel? = nil,
                               loginModel: MenuHelperLoginModel? = nil,
                               urlBarModel: MenuHelperURLBarModel? = nil) -> DefaultMenuHelper {
        return DefaultMenuHelper(webViewModel: webViewModel, loginModel: loginModel, urlBarModel: urlBarModel)
    }
}
