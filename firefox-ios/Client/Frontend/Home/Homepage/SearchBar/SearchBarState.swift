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

    /// One-shot trigger for the animation to vertically move the proxy bar to the top address bar position (translation).
    let startTranslationAnimation: AnimationDirection?

    /// One-shot trigger for the animation to swap the proxy and real address bars (cross fade).
    let startSwapAnimation: AnimationDirection?

    // FIXME: Only use this if we want to move active animation imperative state to lens?
    /// If the search bar translation is currently animating. May be used to override real address bar or proxy center
    /// search bar visibility requirements.
    let isAnimatingTranslation: Bool

    // FIXME: Only use this if we want to move active animation imperative state to lens?
    /// If the search bar swap is currently animating. May be used to override real address bar or proxy center search bar
    /// visibility requirements.
    let isAnimatingSwap: Bool

    init(windowUUID: WindowUUID) {
        self.init(
            windowUUID: windowUUID,
            isCenterSearchEnabled: false,
            startTranslationAnimation: nil,
            startSwapAnimation: nil,
            isAnimatingTranslation: false,
            isAnimatingSwap: false
        )
    }

    init(
        windowUUID: WindowUUID,
        isCenterSearchEnabled: Bool,
        startTranslationAnimation: AnimationDirection?,
        startSwapAnimation: AnimationDirection?,
        isAnimatingTranslation: Bool,
        isAnimatingSwap: Bool
    ) {
        self.windowUUID = windowUUID
        self.isCenterSearchEnabled = isCenterSearchEnabled
        self.startTranslationAnimation = startTranslationAnimation
        self.startSwapAnimation = startSwapAnimation
        self.isAnimatingTranslation = isAnimatingTranslation
        self.isAnimatingSwap = isAnimatingSwap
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
                .copy(startTranslationAnimation: .startEditing)
                .copy(isAnimatingTranslation: true)

        case .didFinishAnimatingCenterSearchBarTranslation(let direction):
            switch direction {
            case .startEditing:
                return state
                    .resetTransientState()
                    .copy(startSwapAnimation: .startEditing)
                    .copy(isAnimatingTranslation: false)
                    .copy(isAnimatingSwap: true)

            case .stopEditing:
                return state
                    .resetTransientState()
                    .copy(isAnimatingTranslation: false)
            }

        case .didFinishAnimatingCenterSearchBarSwap(let direction):
            switch direction {
            case .startEditing:
                return state
                    .resetTransientState()
                    .copy(isAnimatingSwap: false)

            case .stopEditing:
                return state
                    .resetTransientState()
                    .copy(startTranslationAnimation: .stopEditing)
                    .copy(isAnimatingTranslation: true)
            }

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
                .copy(startSwapAnimation: .stopEditing)
                .copy(isAnimatingSwap: true)

        default:
            return defaultState(from: state)
        }
    }

    static func defaultState(from state: SearchBarState) -> SearchBarState {
        return SearchBarState(
            windowUUID: state.windowUUID,
            isCenterSearchEnabled: state.isCenterSearchEnabled,
            startTranslationAnimation: nil,
            startSwapAnimation: nil,
            isAnimatingTranslation: state.isAnimatingTranslation,
            isAnimatingSwap: state.isAnimatingSwap
        )
    }
}
