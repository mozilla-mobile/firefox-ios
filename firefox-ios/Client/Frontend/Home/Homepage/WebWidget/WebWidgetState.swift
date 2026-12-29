// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux

/// State for the homepage section that hosts web widgets.
struct WebWidgetState: StateType, Equatable, Hashable {
    var windowUUID: WindowUUID
    let shouldShowSection: Bool

    init(
        featureFlagsProvider: FeatureFlagProviding = AppContainer.shared.resolve(),
        windowUUID: WindowUUID
    ) {
        self.init(
            windowUUID: windowUUID,
            shouldShowSection: featureFlagsProvider.isEnabled(.homepageWebWidget)
        )
    }

    private init(windowUUID: WindowUUID, shouldShowSection: Bool) {
        self.windowUUID = windowUUID
        self.shouldShowSection = shouldShowSection
    }

    static let reducer: Reducer<Self> = (legacyReducer, modernReducer)

    static let modernReducer: ReducerMethod<Self> = { state, _, _ in
        return defaultState(from: state)
    }

    static let legacyReducer: LegacyReducerMethod<Self> = { state, _ in
        return defaultState(from: state)
    }

    static func defaultState(from state: WebWidgetState) -> WebWidgetState {
        return WebWidgetState(
            windowUUID: state.windowUUID,
            shouldShowSection: state.shouldShowSection
        )
    }
}
