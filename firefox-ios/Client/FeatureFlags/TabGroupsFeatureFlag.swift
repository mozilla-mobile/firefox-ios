// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common

enum TabGroupsFeatureFlag {
    static var isEnabled: Bool {
        let provider: FeatureFlagProviding = AppContainer.shared.resolve()
        return provider.isEnabled(.tabGroups)
    }

    /// Tab Groups across windows. Requires Tab Groups.
    static var isMultiWindowEnabled: Bool {
        let provider: FeatureFlagProviding = AppContainer.shared.resolve()
        return provider.isEnabled(.tabGroups) && provider.isEnabled(.tabGroupsMultiWindow)
    }
}
