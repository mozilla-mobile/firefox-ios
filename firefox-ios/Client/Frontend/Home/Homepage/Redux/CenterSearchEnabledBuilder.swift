// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import ToolbarKit

enum CenterSearchEnabledBuilder {
    /// Returns true if the center search should be embedded within the normal homepage. Embed only happens for iPhones.
    /// - Parameters:
    ///   - isCenterSearchEnabled: Whether the feature flag is enabled.
    ///   - toolbarPosition: The position of the toolbar. The embed only happens for .top toolbar position.
    @MainActor
    static func getShouldEmbedCenterSearch(
        isCenterSearchEnabled: Bool,
        shouldHideEmbeddedSearchBarWhileEditing: Bool,
        toolbarPosition: AddressToolbarPosition,
    ) -> Bool {
        let isPhone = UIDevice.current.userInterfaceIdiom == .phone

        // FIXME: We should actually have a property in BVC State which knows this so it doesn't have to be inferred
        // FIXME: We need to know if private or not, does that live in Redux state anywhere?
        return isCenterSearchEnabled
               && toolbarPosition == .top
               && isPhone
               && !shouldHideEmbeddedSearchBarWhileEditing
    }
}
