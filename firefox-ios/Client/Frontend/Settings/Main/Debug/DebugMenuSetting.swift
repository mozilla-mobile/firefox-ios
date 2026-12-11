// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

final class DebugMenuSetting: Setting {
    private weak var settingsDelegate: SettingsFlowDelegate?

    override var accessoryView: UIImageView? {
        guard let theme else { return nil }
        return SettingDisclosureUtility.buildDisclosureIndicator(theme: theme)
    }
    override var accessibilityIdentifier: String? { return AccessibilityIdentifiers.Settings.Debug.menu }

    init(settingsDelegate: SettingsFlowDelegate?) {
        self.settingsDelegate = settingsDelegate
        super.init(title: NSAttributedString(string: "Debug Menu"))
    }

    override func onClick(_ navigationController: UINavigationController?) {
        settingsDelegate?.showDebugSettings()
    }
}
