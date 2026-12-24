// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// Child settings pages debug actions
@MainActor
protocol AppSettingsDebugDelegate: AnyObject, SharedSettingsDelegate {
    func pressedVersion()
    func pressedShowTour()
}

@MainActor
protocol DebugSettingsDelegate: AnyObject, SharedSettingsDelegate {
    func pressedExperiments()
    func pressedFirefoxSuggest()
    func pressedOpenFiftyTabs()
    func pressedDebugFeatureFlags()
    func pressedAddShortcuts()
    func pressedOffloadBackgroundWebViews()
}
