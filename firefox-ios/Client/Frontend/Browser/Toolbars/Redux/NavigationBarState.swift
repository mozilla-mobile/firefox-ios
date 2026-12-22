// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ModifiedCopy
import Redux

enum NavigationBarMiddleButtonType: String, Equatable, CaseIterable {
    case home
    case newTab

    var label: String {
        return switch self {
        case .home:
            .Settings.Appearance.NavigationToolbar.Home
        case .newTab:
            .Settings.Appearance.NavigationToolbar.NewTab
        }
    }

    var imageName: String {
        return switch self {
        case .home:
            StandardImageIdentifiers.Large.home
        case .newTab:
            StandardImageIdentifiers.Large.plus
        }
    }
}

@Copyable
struct NavigationBarState: StateType, Equatable {
    var windowUUID: WindowUUID
    var middleButton: NavigationBarMiddleButtonType
    var isNovaDesignEnabled: Bool

    init(windowUUID: WindowUUID) {
        self.init(windowUUID: windowUUID,
                  middleButton: .newTab,
                  isNovaDesignEnabled: false)
    }

    init(windowUUID: WindowUUID,
         middleButton: NavigationBarMiddleButtonType,
         isNovaDesignEnabled: Bool) {
        self.windowUUID = windowUUID
        self.middleButton = middleButton
        self.isNovaDesignEnabled = isNovaDesignEnabled
    }

    static let reducer: Reducer<Self> = (legacyReducer, modernReducer)

    static let modernReducer: ReducerMethod<Self> = { state, action, actionWindowUUID in
        guard actionWindowUUID == .unavailable || actionWindowUUID == state.windowUUID else {
            return defaultState(from: state)
        }

        if let action = action as? ToolbarMiddlewareModernAction {
            return handleToolbarMiddlewareModern(state: state, action: action)
        } else if let action = action as? ToolbarModernAction {
            return handleToolbarModernAction(state: state, action: action)
        } else {
            return defaultState(from: state)
        }
    }

    // MARK: Specific ModernAction type handlers

    private static func handleToolbarModernAction(state: Self, action: ToolbarModernAction) -> Self {
        switch action {
        case .navigationMiddleButtonDidChange(let middleButton):
            return state.copy(middleButton: middleButton)
        default:
            return defaultState(from: state)
        }
    }

    private static func handleToolbarMiddlewareModern(state: Self, action: ToolbarMiddlewareModernAction) -> Self {
        switch action {
        case .didLoadToolbars(let configuration):
            return state
                .copy(middleButton: configuration.middleButton)
                .copy(isNovaDesignEnabled: configuration.isNovaDesignEnabled)
        }
    }

    static let legacyReducer: LegacyReducerMethod<Self> = { state, action in
        // This state does not handle any legacy actions.
        return defaultState(from: state)
    }

    static func defaultState(from state: NavigationBarState) -> NavigationBarState {
        return NavigationBarState(
            windowUUID: state.windowUUID,
            middleButton: state.middleButton,
            isNovaDesignEnabled: state.isNovaDesignEnabled
        )
    }
}
