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

    /// Whether the embedded center search bar should be hidden. This happens after it has completed its animation to the top
    /// position, where it will then swap with the real address bar implementation so the user can type a search query or
    /// a URL.
    let shouldHideEmbeddedSearchBarWhileEditing: Bool

    /// One-shot trigger for part one of the animation to swap the proxy and real address bars (translation).
    let startAnimatingEmbeddedSearchBarToTop: Bool

    /// One-shot trigger for part two of the animation to swap the proxy and real address bars (cross fade).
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
        // This state does not handle any legacy actions.
        return defaultState(from: state)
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
            // TODO: FXIOS-16914 After the user cancels editing in the real address bar, we need to animate the embedded
            // proxy address bar back into the center of the homepage, reversing our earlier animations.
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
