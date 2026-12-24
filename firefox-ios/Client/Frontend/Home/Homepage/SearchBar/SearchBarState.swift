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
    /// Direction the Center Search animation plays when the user taps the bar (starts editing) or exits typing in the real
    /// address bar (stops editing).
    enum AnimationDirection: Equatable, Sendable {
        case startEditing
        case stopEditing
    }

    var windowUUID: WindowUUID

    /// Whether the embedded center search bar feature is enabled on the homepage
    let isCenterSearchEnabled: Bool

    // TODO: FXIOS-16914 You may need 2 new transient one-shot properties to coordinate the animations in reverse...
    // TODO: FXIOS-16914 Probably we make these enums so we play the animation forward/backward
    /// One-shot trigger for part one of the animation to swap the proxy and real address bars (translation).
    let startAnimatingEmbeddedSearchBarToTop: Bool

    // TODO: FXIOS-16914 Probably we make these enums so we play the animation forward/backward
    /// One-shot trigger for part two of the animation to swap the proxy and real address bars (cross fade).
    let startAnimatingEmbeddedToRealAddressBarSwap: Bool

    init(windowUUID: WindowUUID) {
        self.init(
            windowUUID: windowUUID,
            isCenterSearchEnabled: false,
            startAnimatingEmbeddedSearchBarToTop: false,
            startAnimatingEmbeddedToRealAddressBarSwap: false
        )
    }

    init(
        windowUUID: WindowUUID,
        isCenterSearchEnabled: Bool,
        startAnimatingEmbeddedSearchBarToTop: Bool,
        startAnimatingEmbeddedToRealAddressBarSwap: Bool
    ) {
        self.windowUUID = windowUUID
        self.isCenterSearchEnabled = isCenterSearchEnabled
        self.startAnimatingEmbeddedSearchBarToTop = startAnimatingEmbeddedSearchBarToTop
        self.startAnimatingEmbeddedToRealAddressBarSwap = startAnimatingEmbeddedToRealAddressBarSwap
    }

    static let reducer: Reducer<Self> = (legacyReducer, modernReducer)

    static let modernReducer: ReducerMethod<Self> = { state, action, actionWindowUUID in
        // Only handle actions on this window
        guard state.windowUUID == actionWindowUUID else { return defaultState(from: state) }

        if let action = action as? HomepageMiddlewareModernAction {
            return handle(homepageMiddlewareAction: action, forWindowUUID: actionWindowUUID, forState: state)
        } else if let action = action as? HomepageModernAction {
            return handle(homepageAction: action, forWindowUUID: actionWindowUUID, forState: state)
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

        default:
            return defaultState(from: state)
        }
    }

    static func defaultState(from state: SearchBarState) -> SearchBarState {
        return SearchBarState(
            windowUUID: state.windowUUID,
            isCenterSearchEnabled: state.isCenterSearchEnabled,
            startAnimatingEmbeddedSearchBarToTop: false,
            startAnimatingEmbeddedToRealAddressBarSwap: false
        )
    }
}
