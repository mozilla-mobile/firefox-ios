// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ModifiedCopy
import Foundation
import Redux
import Shared

/// Which way the Center Search bar animation plays: up to the real address bar when editing starts, or back down into
/// the homepage when editing ends.
enum CenterSearchBarAnimationDirection: Equatable, Sendable {
    case toTop
    case backDown
}

/// State for the Center Search bar that is embedded in the homepage when the Center Search feature is enabled.
@Copyable
struct SearchBarState: StateType, Equatable {
    var windowUUID: WindowUUID

    /// Whether the embedded center search bar feature is enabled on the homepage
    let isCenterSearchEnabled: Bool

    /// One shot trigger for the translation part of the animation between the proxy bar's homepage position and the top
    /// of the screen.
    let embeddedSearchBarTranslation: CenterSearchBarAnimationDirection?

    /// One shot trigger for the cross fade part of the animation between the proxy bar and the real address bar.
    let addressBarSwap: CenterSearchBarAnimationDirection?

    init(windowUUID: WindowUUID) {
        self.init(
            windowUUID: windowUUID,
            isCenterSearchEnabled: false,
            embeddedSearchBarTranslation: nil,
            addressBarSwap: nil
        )
    }

    init(
        windowUUID: WindowUUID,
        isCenterSearchEnabled: Bool,
        embeddedSearchBarTranslation: CenterSearchBarAnimationDirection?,
        addressBarSwap: CenterSearchBarAnimationDirection?
    ) {
        self.windowUUID = windowUUID
        self.isCenterSearchEnabled = isCenterSearchEnabled
        self.embeddedSearchBarTranslation = embeddedSearchBarTranslation
        self.addressBarSwap = addressBarSwap
    }

    static let reducer: Reducer<Self> = (legacyReducer, modernReducer)

    static let modernReducer: ReducerMethod<Self> = { state, action, actionWindowUUID in
        // Only handle actions on this window
        guard state.windowUUID == actionWindowUUID else { return defaultState(from: state) }

        if let action = action as? HomepageMiddlewareModernAction {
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
                .copy(embeddedSearchBarTranslation: .toTop)

        case .didFinishTranslatingEmbeddedCenterSearchBar(let direction):
            guard direction == .toTop else { return defaultState(from: state) }
            return state
                .resetTransientState()
                .copy(addressBarSwap: .toTop)

        case .didFinishAnimatingEmbeddedToRealAddressBarSwap(let direction):
            guard direction == .backDown else { return defaultState(from: state) }
            return state
                .resetTransientState()
                .copy(embeddedSearchBarTranslation: .backDown)

        default:
            return defaultState(from: state)
        }
    }

    private static func handle(
        toolbarAction action: ToolbarModernAction,
        forWindowUUID windowUUID: WindowUUID,
        forState state: Self
    ) -> Self {
        switch action {
        case .cancelEdit:
            return state
                .resetTransientState()
                .copy(addressBarSwap: .backDown)
        default:
            return defaultState(from: state)
        }
    }

    static func defaultState(from state: SearchBarState) -> SearchBarState {
        return SearchBarState(
            windowUUID: state.windowUUID,
            isCenterSearchEnabled: state.isCenterSearchEnabled,
            embeddedSearchBarTranslation: nil,
            addressBarSwap: nil
        )
    }
}
