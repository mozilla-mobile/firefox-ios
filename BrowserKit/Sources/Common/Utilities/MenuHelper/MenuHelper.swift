// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

/// Adds custom edit menu items in different parts of our applications, mainly on different textfields type.
/// Items are inserted as responder-chain `UICommand`s, so they only show when a responder in the chain
/// can perform their action (see `canPerformAction(_:withSender:)`).
public protocol MenuHelper {
    @MainActor
    func buildMenu(with builder: UIMenuBuilder)
}

public final class DefaultMenuHelper: MenuHelper {
    private let webViewModel: MenuHelperWebViewModel?
    private let loginModel: MenuHelperLoginModel?
    private let urlBarModel: MenuHelperURLBarModel?

    public init(webViewModel: MenuHelperWebViewModel?,
                loginModel: MenuHelperLoginModel?,
                urlBarModel: MenuHelperURLBarModel?) {
        self.webViewModel = webViewModel
        self.loginModel = loginModel
        self.urlBarModel = urlBarModel
    }

    @MainActor
    public func buildMenu(with builder: UIMenuBuilder) {
        guard builder.system == .context else { return }

        let menu = UIMenu(options: .displayInline, children: commands())
        builder.insertChild(menu, atEndOfMenu: .root)
    }

    @MainActor
    func commands() -> [UICommand] {
        var commands = [UICommand]()

        if let webViewModel {
            commands.append(contentsOf: [
                UICommand(title: webViewModel.searchTitle, action: MenuHelperWebViewModel.selectorSearchWith),
                UICommand(title: webViewModel.findInPageTitle, action: MenuHelperWebViewModel.selectorFindInPage)
            ])
        }

        if let loginModel {
            commands.append(contentsOf: [
                UICommand(title: loginModel.openAndFillTitle, action: MenuHelperLoginModel.selectorOpenAndFill),
                UICommand(title: loginModel.revealPasswordTitle, action: MenuHelperLoginModel.selectorReveal),
                UICommand(title: loginModel.hidePasswordTitle, action: MenuHelperLoginModel.selectorHide),
                UICommand(title: loginModel.copyItemTitle, action: MenuHelperLoginModel.selectorCopy)
            ])
        }

        if let urlBarModel {
            commands.append(UICommand(title: urlBarModel.pasteAndGoTitle, action: MenuHelperURLBarModel.selectorPasteAndGo))
        }

        return commands
    }
}
