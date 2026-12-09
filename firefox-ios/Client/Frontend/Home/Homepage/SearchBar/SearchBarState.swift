// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ModifiedCopy
import Foundation
import Redux
import Shared

/// State for the Center Search bar that is embedded in the homepage when the Center Search feature is enabled.
@Copyable
struct SearchBarState: StateType, Equatable {
    var windowUUID: WindowUUID

    /// Whether the embedded center search bar feature is enabled on the homepage
    let isCenterSearchEnabled: Bool

    init(windowUUID: WindowUUID) {
        self.init(
            windowUUID: windowUUID,
            isCenterSearchEnabled: false
        )
    }

    init(
        windowUUID: WindowUUID,
        isCenterSearchEnabled: Bool
    ) {
        self.windowUUID = windowUUID
        self.isCenterSearchEnabled = isCenterSearchEnabled
    }

    static let reducer: Reducer<Self> = (legacyReducer, modernReducer)

    static let modernReducer: ReducerMethod<Self> = { state, action, actionWindowUUID in
        // Only handle actions on this window
        guard state.windowUUID == actionWindowUUID else { return defaultState(from: state) }

        if let action = action as? HomepageMiddlewareModernAction {
            return handle(homepageMiddlewareAction: action, forWindowUUID: actionWindowUUID, forState: state)
        } else {
            return defaultState(from: state)
        }
    }

    static let legacyReducer: LegacyReducerMethod<Self> = { state, action in
        // This state does not handle any legacy actions.
        return defaultState(from: state)
    }

    private static func handle(
        homepageMiddlewareAction action: HomepageMiddlewareModernAction,
        forWindowUUID windowUUID: WindowUUID,
        forState state: Self
    ) -> Self {
        switch action {
        case .didInitializeCenterSearch(let isEnabled):
            return state
                .resetTransientState()
                .copy(isCenterSearchEnabled: isEnabled)
        }
    }

    static func defaultState(from state: SearchBarState) -> SearchBarState {
        return SearchBarState(
            windowUUID: state.windowUUID,
            isCenterSearchEnabled: state.isCenterSearchEnabled
        )
    }
}
