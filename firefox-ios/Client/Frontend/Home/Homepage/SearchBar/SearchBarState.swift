// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ModifiedCopy
import Foundation
import Redux
import Shared

/// State for the search bar section that is used in the homepage
@Copyable
struct SearchBarState: StateType, Equatable {
    var windowUUID: WindowUUID

    /// Whether the embedded center search bar is enabled on the homepage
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

        // Only handle HomepageMiddlewareModernActionType actions right now in this modern reducer
        guard let action = action as? HomepageMiddlewareModernActionType else { return defaultState(from: state) }

        switch action {
        case HomepageMiddlewareModernActionType.didInitializeCenterSearch(let isEnabled):
            return state.copy(isCenterSearchEnabled: isEnabled)
        }
    }

    static let legacyReducer: LegacyReducerMethod<Self> = { state, action in
        guard action.windowUUID == .unavailable || action.windowUUID == state.windowUUID
        else {
            return defaultState(from: state)
        }

        switch action.actionType {
        case HomepageMiddlewareActionType.configuredSearchBar:
            return handleSearchBarInitialization(action: action, state: state)

            // IHC - Probably we only need to do something in BVC
//        case HomepageActionType.viewWillAppear:
//            return state.copy(isHomepageVisible: true)

            // IHC - Probably we only need to do something in BVC
//        case HomepageActionType.viewWillDisappear:
//            return state
//                .copy(isShowingCenterSearchBar: false)
//                .copy(isHomepageVisible: false)

        // Hide homepage search bar when entering zero search state or editing
        case GeneralBrowserActionType.enteredZeroSearchScreen,
            ToolbarActionType.didStartEditingUrl:
            // FIXME do we actually want to do this or is this a simple lens calculation? if editing, hide bar.
            fallthrough
//            return handleHidingSearchBar(action: action, state: state)
        default:
            return defaultState(from: state)
        }
    }

    private static func handleSearchBarInitialization(action: Action, state: Self) -> SearchBarState {
        guard let isCenterSearchEnabled = (action as? HomepageAction)?.isCenterSearchEnabled else {
            return defaultState(from: state)
        }

        return state.copy(isCenterSearchEnabled: isCenterSearchEnabled)

//        return state.copy(
//            isShowingCenterSearchBar: isCenterSearchEnabled && state.isHomepageVisible
//        )
    }

//    private static func handleHidingSearchBar(action: Action, state: Self) -> SearchBarState {
//        return state.copy(
//            isShowingCenterSearchBar: false
//        )
//    }

    static func defaultState(from state: SearchBarState) -> SearchBarState {
        return SearchBarState(
            windowUUID: state.windowUUID,
            isCenterSearchEnabled: state.isCenterSearchEnabled
        )
    }
}
