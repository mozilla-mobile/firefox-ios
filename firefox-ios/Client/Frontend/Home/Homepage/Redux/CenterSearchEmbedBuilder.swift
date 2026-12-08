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
    /// IMPORTANT NOTE: Center Search experiment currently targets iPhone **portrait** orientation only. So this must be used
    /// in concert with the `isOrientationCompatibleWithCenterSearch` to check for whether all requirements are met for the
    /// Center Search embed to happen.
    ///
    /// - Parameters:
    ///   - isCenterSearchEnabled: Whether the feature flag is enabled.
    ///   - addressBarIsEditing: Whether the user is currently typing in the real address bar.
    ///   - toolbarPosition: The position of the toolbar. The embed only happens for .top toolbar position.
    ///   - isPhone: Whether the current device is an iPhone.
    @MainActor
    static func getShouldEmbedCenterSearch(
        isCenterSearchEnabled: Bool,
        addressBarIsEditing: Bool,
        toolbarPosition: AddressToolbarPosition,
        isPhone: Bool = UIDevice.current.userInterfaceIdiom == .phone
    ) -> Bool {
        return isCenterSearchEnabled
               && toolbarPosition == .top
               && isPhone
               && !addressBarIsEditing
    }

    /// The Center Search can only be embedded when the user is on an iPhone in portrait orientation.
    ///
    /// Note:
    /// This check is outside of the `getShouldEmbedCenterSearch` because device orientation changes are handled imperatively
    /// in the BrowserViewController today (i.e. no Redux actions are triggered on orientation changes, which we would need
    /// to trigger calls to `newState()`.
    @MainActor
    static func isOrientationCompatibleWithCenterSearch(givenSize size: CGSize) -> Bool {
        let isPortraitOrientation = size.height > size.width

        return isPortraitOrientation
    }
}
