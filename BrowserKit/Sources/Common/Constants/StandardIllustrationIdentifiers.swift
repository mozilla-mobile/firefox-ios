// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// This struct defines all the standard illustration identifiers used in the app.
/// When adding new identifiers, please respect alphabetical order.
/// Sing the song if you must.
public enum StandardIllustrationIdentifiers {
    // Custom illustrations exported at feature-specific dimensions
    public enum Exports {
        public static let illSyncSignedInCamera = "illSyncSignedInCamera"
        public static let kitBookmarksEmpty = "kitBookmarksEmpty"
        public static let kitDefaultBrowserHomeMenu = "kitDefaultBrowserHomeMenu"
        public static let kitPrivacyPanelNotSecure = "kitPrivacyPanelNotSecure"
        public static let kitPrivacyPanelOff = "kitPrivacyPanelOff"
        public static let kitPrivacyPanelSecure = "kitPrivacyPanelSecure"
        public static let picShieldCheckmark = "picShieldCheckmark"
    }

    // Kit illustrations from the shared library
    public enum Kit {
        public static let kitCheckmark = "kitCheckmark"
        public static let kitCloseupCautiousHole = "kitCloseupCautiousHole"
    }
}
