// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import ToolbarKit

enum CenterSearchEmbedBuilder {
    /// Returns `true` if the Center Search should be embedded within the normal homepage.
    /// The embed only happens for iPhones who have the address bar position set to `top` in Settings. The proxy bar is
    /// hidden while the user is typing in the real address bar.
    ///
    /// - Parameters:
    ///   - isCenterSearchEnabled: Whether the feature flag is enabled.
    ///   - addressBarIsEditing: Whether the user is currently typing in the real address bar.
    ///   - toolbarPosition: The position of the toolbar. The embed only happens for .top toolbar position.
    @MainActor
    static func getShouldEmbedCenterSearch(
        isCenterSearchEnabled: Bool,
        addressBarIsEditing: Bool,
        toolbarPosition: AddressToolbarPosition,
    ) -> Bool {
        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        let isPortraitOrientation = UIDevice.current.orientation == .portrait

        return isCenterSearchEnabled
               && toolbarPosition == .top
               && isPhone
               && isPortraitOrientation
               && !addressBarIsEditing
    }
}
