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

    /// Whether the embedded search bar should be hidden. This happens after it has completed its animation to the top
    /// position, where it will then swap with the real address bar implementation so the user can type a search query or
    /// a URL.
    let shouldHideEmbeddedSearchBarWhileEditing: Bool

    let startAnimatingEmbeddedSearchBarToTop: Bool
    let startAnimatingEmbeddedToRealAddressBarSwap: Bool

    init(windowUUID: WindowUUID) {
        self.init(
            windowUUID: windowUUID,
            isCenterSearchEnabled: false,
            shouldHideEmbeddedSearchBarWhileEditing: false,
            startAnimatingEmbeddedSearchBarToTop: false,
            startAnimatingEmbeddedToRealAddressBarSwap: false
        )
    }

    init(
        windowUUID: WindowUUID,
        isCenterSearchEnabled: Bool,
        shouldHideEmbeddedSearchBarWhileEditing: Bool,
        startAnimatingEmbeddedSearchBarToTop: Bool,
        startAnimatingEmbeddedToRealAddressBarSwap: Bool
    ) {
        self.windowUUID = windowUUID
        self.isCenterSearchEnabled = isCenterSearchEnabled
        self.shouldHideEmbeddedSearchBarWhileEditing = shouldHideEmbeddedSearchBarWhileEditing
        self.startAnimatingEmbeddedSearchBarToTop = startAnimatingEmbeddedSearchBarToTop
        self.startAnimatingEmbeddedToRealAddressBarSwap = startAnimatingEmbeddedToRealAddressBarSwap
    }

    static let reducer: Reducer<Self> = (legacyReducer, modernReducer)

    static let modernReducer: ReducerMethod<Self> = { state, action, actionWindowUUID in
        // Only handle actions on this window
        guard state.windowUUID == actionWindowUUID else { return defaultState(from: state) }

        if let action = action as? HomepageMiddlewareModernActionType {
            return handle(homepageMiddlewareAction: action, forWindowUUID: actionWindowUUID, forState: state)
        } else if let action = action as? HomepageModernAction {
            return handle(homepageAction: action, forWindowUUID: actionWindowUUID, forState: state)
        } else if let action = action as? ToolbarModernAction {
            return handle(toolbarAction: action, forWindowUUID: actionWindowUUID, forState: state)
        } else {
            return defaultState(from: state)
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
    }

    // MARK: Specific ModernAction type handlers

    private static func handle(
        homepageMiddlewareAction action: HomepageMiddlewareModernActionType,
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

    private static func handle(
        homepageAction action: HomepageModernAction,
        forWindowUUID windowUUID: WindowUUID,
        forState state: Self
    ) -> Self {
        switch action {
        case .didTapEmbeddedCenterSearchBar:
            return state
                .resetTransientState()
                .copy(startAnimatingEmbeddedSearchBarToTop: true)

        case .didFinishTranslatingEmbeddedCenterSearchBarToTop:
            // Should BVCState coordinates the next animation? Can that happen via Lens? Is that insane??
            //                return defaultState(from: state)
            return state
                .resetTransientState()
                .copy(startAnimatingEmbeddedToRealAddressBarSwap: true)

        case .didFinishAnimatingEmbeddedToRealAddressBarSwap:
            return state
                .resetTransientState()
                .copy(shouldHideEmbeddedSearchBarWhileEditing: true)
        }
    }

    private static func handle(
        toolbarAction action: ToolbarModernAction,
        forWindowUUID windowUUID: WindowUUID,
        forState state: Self
    ) -> Self {
        switch action {
        case .cancelEdit:
            // After the user cancels editing in the real address bar, we need to animate the embedded proxy address
            // bar back into the center of the homepage, reversing our earlier animations.
            return state
                .resetTransientState()
                .copy(shouldHideEmbeddedSearchBarWhileEditing: false)
        default:
            return defaultState(from: state)
        }
    }

    static func defaultState(from state: SearchBarState) -> SearchBarState {
        return SearchBarState(
            windowUUID: state.windowUUID,
            isCenterSearchEnabled: state.isCenterSearchEnabled,
            shouldHideEmbeddedSearchBarWhileEditing: state.shouldHideEmbeddedSearchBarWhileEditing,
            startAnimatingEmbeddedSearchBarToTop: false,
            startAnimatingEmbeddedToRealAddressBarSwap: false
        )
    }
}
