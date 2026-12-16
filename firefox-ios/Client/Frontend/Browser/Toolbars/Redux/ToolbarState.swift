// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ModifiedCopy
import Redux
import ToolbarKit

@Copyable
struct ToolbarState: ScreenState, Sendable {
    var windowUUID: WindowUUID
    /// The position of the address toolbar. The reducer only copies the value it receives, it does not resolve it.
    /// The UI layer (`BrowserViewController.searchBarPositionDidChange`) overrides the position selected by the
    /// user in settings when the layout can't show the bottom toolbar (iPhone landscape),
    /// and dispatches `toolbarPositionChanged` with that effective position.
    /// Note: `didLoadToolbars` is dispatched with the user's selected position, before this override.
    /// TODO: Move this logic into the reducer/middleware, so Redux owns the user preference and the effective position.
    var toolbarPosition: AddressToolbarPosition
    var toolbarLayout: ToolbarLayoutStyle
    var tabTrayButtonStyle: TabTrayButtonStyle
    var isPrivateMode: Bool
    var addressToolbar: AddressBarState
    var navigationToolbar: NavigationBarState
    let isShowingNavigationToolbar: Bool
    let isShowingTopTabs: Bool
    let canGoBack: Bool
    let canGoForward: Bool
    var numberOfTabs: Int
    var showMenuWarningBadge: Bool
    var canShowNavigationHint: Bool
    var shouldAnimate: Bool
    var isTranslucent: Bool
    var isTranslationsEnabled: Bool
    var previousTabScreenshot: UIImage?
    var nextTabScreenshot: UIImage?
    // Whether the address bar renders as its full toolbar or its minimized "pill" shape
    var isAddressBarMinimized: Bool
    // When a web form's keyboard accessory view is visible on a bottom-positioned address bar.
    var isAccessoryViewVisible: Bool
    // Whether the page content is scrolled past the top; the address toolbar border depends on it
    var isScrolled: Bool

    init(appState: AppState, uuid: WindowUUID) {
        guard let toolbarState = appState.componentState(
            ToolbarState.self,
            for: .toolbar,
            window: uuid)
        else {
            self.init(windowUUID: uuid)
            return
        }

        self.init(windowUUID: toolbarState.windowUUID,
                  toolbarPosition: toolbarState.toolbarPosition,
                  toolbarLayout: toolbarState.toolbarLayout,
                  tabTrayButtonStyle: toolbarState.tabTrayButtonStyle,
                  isPrivateMode: toolbarState.isPrivateMode,
                  addressToolbar: toolbarState.addressToolbar,
                  navigationToolbar: toolbarState.navigationToolbar,
                  isShowingNavigationToolbar: toolbarState.isShowingNavigationToolbar,
                  isShowingTopTabs: toolbarState.isShowingTopTabs,
                  canGoBack: toolbarState.canGoBack,
                  canGoForward: toolbarState.canGoForward,
                  numberOfTabs: toolbarState.numberOfTabs,
                  showMenuWarningBadge: toolbarState.showMenuWarningBadge,
                  canShowNavigationHint: toolbarState.canShowNavigationHint,
                  shouldAnimate: toolbarState.shouldAnimate,
                  isTranslucent: toolbarState.isTranslucent,
                  isTranslationsEnabled: toolbarState.isTranslationsEnabled,
                  previousTabScreenshot: toolbarState.previousTabScreenshot,
                  nextTabScreenshot: toolbarState.nextTabScreenshot,
                  isAddressBarMinimized: toolbarState.isAddressBarMinimized,
                  isAccessoryViewVisible: toolbarState.isAccessoryViewVisible,
                  isScrolled: toolbarState.isScrolled
        )
    }

    init(windowUUID: WindowUUID) {
        self.init(
            windowUUID: windowUUID,
            toolbarPosition: .top,
            toolbarLayout: .version1,
            tabTrayButtonStyle: .number,
            isPrivateMode: false,
            addressToolbar: AddressBarState(windowUUID: windowUUID),
            navigationToolbar: NavigationBarState(windowUUID: windowUUID),
            isShowingNavigationToolbar: true,
            isShowingTopTabs: false,
            canGoBack: false,
            canGoForward: false,
            numberOfTabs: 1,
            showMenuWarningBadge: false,
            canShowNavigationHint: false,
            shouldAnimate: true,
            isTranslucent: false,
            isTranslationsEnabled: true,
            previousTabScreenshot: nil,
            nextTabScreenshot: nil,
            isAddressBarMinimized: false,
            isAccessoryViewVisible: false,
            isScrolled: false
        )
    }

    init(
        windowUUID: WindowUUID,
        toolbarPosition: AddressToolbarPosition,
        toolbarLayout: ToolbarLayoutStyle,
        tabTrayButtonStyle: TabTrayButtonStyle,
        isPrivateMode: Bool,
        addressToolbar: AddressBarState,
        navigationToolbar: NavigationBarState,
        isShowingNavigationToolbar: Bool,
        isShowingTopTabs: Bool,
        canGoBack: Bool,
        canGoForward: Bool,
        numberOfTabs: Int,
        showMenuWarningBadge: Bool,
        canShowNavigationHint: Bool,
        shouldAnimate: Bool,
        isTranslucent: Bool,
        isTranslationsEnabled: Bool,
        previousTabScreenshot: UIImage?,
        nextTabScreenshot: UIImage?,
        isAddressBarMinimized: Bool,
        isAccessoryViewVisible: Bool,
        isScrolled: Bool
    ) {
        self.windowUUID = windowUUID
        self.toolbarPosition = toolbarPosition
        self.toolbarLayout = toolbarLayout
        self.tabTrayButtonStyle = tabTrayButtonStyle
        self.isPrivateMode = isPrivateMode
        self.addressToolbar = addressToolbar
        self.navigationToolbar = navigationToolbar
        self.isShowingNavigationToolbar = isShowingNavigationToolbar
        self.isShowingTopTabs = isShowingTopTabs
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.numberOfTabs = numberOfTabs
        self.showMenuWarningBadge = showMenuWarningBadge
        self.canShowNavigationHint = canShowNavigationHint
        self.shouldAnimate = shouldAnimate
        self.isTranslucent = isTranslucent
        self.isTranslationsEnabled = isTranslationsEnabled
        self.previousTabScreenshot = previousTabScreenshot
        self.nextTabScreenshot = nextTabScreenshot
        self.isAddressBarMinimized = isAddressBarMinimized
        self.isAccessoryViewVisible = isAccessoryViewVisible
        self.isScrolled = isScrolled
    }

    static let reducer: Reducer<Self> = (legacyReducer, modernReducer)

    static let modernReducer: ReducerMethod<Self> = { state, action, actionWindowUUID in
        guard actionWindowUUID == .unavailable || actionWindowUUID == state.windowUUID else {
            return defaultState(from: state)
        }

        if let action = action as? ToolbarMiddlewareModernAction {
            return handleToolbarMiddlewareModern(toolbarMiddlewareAction: action,
                                                 forWindowUUID: actionWindowUUID,
                                                 forState: state)
        } else if let action = action as? ToolbarModernAction {
            return handleToolbarModernAction(toolbarAction: action, forWindowUUID: actionWindowUUID, forState: state)
        } else {
            return defaultState(from: state)
        }
    }

    // MARK: Specific ModernAction type handlers

    @MainActor
    private static func handleToolbarModernAction(toolbarAction action: ToolbarModernAction,
                                                  forWindowUUID actionWindowUUID: WindowUUID,
                                                  forState state: Self) -> ToolbarState {
        switch action {
        case .userDidScroll(let minimizeAddressBar):
            // Don't minimize while editing: minimizing disables interaction on the focused URL text field.
            return state.copy(isAddressBarMinimized: minimizeAddressBar && !state.addressToolbar.isEditing)

        case .accessoryViewVisibilityChanged(let isVisible):
            // Don't force-minimize while the user is editing the address bar — editing shows its
            // own overlay UI, and minimizing here would visibly shrink the bar mid-edit.
            let shouldMinimize = isVisible && !state.addressToolbar.isEditing
            return state
                .copy(isAccessoryViewVisible: isVisible)
                .copy(isAddressBarMinimized: shouldMinimize ? true : state.isAddressBarMinimized)

        case .keyboardDidHide:
            // The accessory view visible state needs to be reseted when the keyboard hides
            return state
                .copy(isAddressBarMinimized: false)
                .copy(isAccessoryViewVisible: false)

        case .animationStateChanged(let shouldAnimate):
            return state.copy(shouldAnimate: shouldAnimate)

        case .translucencyDidChange(let isTranslucent):
            return state.copy(isTranslucent: isTranslucent)

        case .showMenuWarningBadge(let isShown):
            return state.copy(showMenuWarningBadge: isShown)

        case .navigationHintAvailabilityChanged(let canShow):
            return state.copy(canShowNavigationHint: canShow)

        case .didSetTabScreenshot(let previousTabScreenshot, let nextTabScreenshot):
            return state
                .copy(previousTabScreenshot: previousTabScreenshot)
                .copy(nextTabScreenshot: nextTabScreenshot)

        case .backForwardButtonStateChanged(let canGoBack, let canGoForward):
            return state
                .copy(canGoBack: canGoBack ?? state.canGoBack)
                .copy(canGoForward: canGoForward ?? state.canGoForward)

        case .didKeyboardRequestChange, .cancelEdit, .searchTermDidSet, .lockIconChanged,
             .searchTermDidChange, .searchTermDidClear, .websiteLoadingStateDidChange,
             .canSummarizeDidChange, .readerModeStateDidChange:
            // AddressBarState is a nested sub-state, forwards modern call to AddressBarState
            return state.copy(addressToolbar: AddressBarState.reducer.modernReducer(state.addressToolbar,
                                                                                    action,
                                                                                    actionWindowUUID))
        case .didStartEditingUrl:
            // Editing restores a minimized address bar and re-enables the animations disabled by the tab tray
            // and tab swipes.
            return state
                .copy(addressToolbar: AddressBarState.reducer.modernReducer(state.addressToolbar,
                                                                            action,
                                                                            actionWindowUUID))
                .copy(isAddressBarMinimized: false)
                .copy(shouldAnimate: true)

        case .numberOfTabsChanged(let count):
            return state.copy(numberOfTabs: count)

        case .navigationMiddleButtonDidChange:
            return state.copy(navigationToolbar: NavigationBarState.reducer.modernReducer(state.navigationToolbar,
                                                                                          action,
                                                                                          actionWindowUUID))

        case .toolbarPositionChanged(let position):
            return state.copy(toolbarPosition: addressToolbarPositionFromSearchBarPosition(position))

        case .traitCollectionDidChange(let isShowingNavigationToolbar, let isShowingTopTabs):
            return state
                .copy(isShowingNavigationToolbar: isShowingNavigationToolbar)
                .copy(isShowingTopTabs: isShowingTopTabs)
        case .urlDidChange(let configuration):
            return handleURLDidChange(state: state,
                                      action: action,
                                      windowUUID: actionWindowUUID,
                                      configuration: configuration)
        }
    }

    @MainActor
    private static func handleToolbarMiddlewareModern(toolbarMiddlewareAction action: ToolbarMiddlewareModernAction,
                                                      forWindowUUID actionWindowUUID: WindowUUID,
                                                      forState state: Self) -> ToolbarState {
        switch action {
        case .didLoadToolbars(let configuration):
            return handleDidLoadToolbars(state: state,
                                         action: action,
                                         configuration: configuration,
                                         windowUUID: actionWindowUUID)
        }
    }

    @MainActor
    private static func handleURLDidChange(state: Self,
                                           action: ModernAction,
                                           windowUUID: WindowUUID,
                                           configuration: URLDidChangeConfiguration) -> ToolbarState {
        return state
            .copy(isPrivateMode: configuration.isPrivate)
            .copy(addressToolbar: AddressBarState.reducer.modernReducer(state.addressToolbar,
                                                                        action,
                                                                        windowUUID))
            .copy(isShowingNavigationToolbar: configuration.isShowingNavigationToolbar ?? state.isShowingNavigationToolbar)
            .copy(canGoBack: configuration.canGoBack)
            .copy(canGoForward: configuration.canGoForward)
            .copy(isScrolled: configuration.scrollOffset.y > 0)
    }

    static let legacyReducer: LegacyReducerMethod<Self> = { state, action in
        return handleReducer(state: state, action: action)
    }

    @MainActor
    private static func handleReducer(state: ToolbarState, action: Action) -> ToolbarState {
        // Only process actions for the current window
        guard action.windowUUID == .unavailable || action.windowUUID == state.windowUUID
        else {
            return defaultState(from: state)
        }

        switch action.actionType {
        case ToolbarMiddlewareActionType.googleLensAvailabilityDidChange,
            TranslationsActionType.didStartTranslatingPage,
            TranslationsActionType.translationCompleted,
            TranslationsActionType.receivedTranslationLanguage,
            TranslationsActionType.didReceiveErrorTranslating,
            TranslationsActionType.didTranslationSettingsChange:
            return handleToolbarUpdates(state: state, action: action)

        case GeneralBrowserActionType.showToast:
            return handleShowToast(state: state, action: action)

        case GeneralBrowserMiddlewareActionType.websiteDidScroll:
            return handleScrollOffsetChanged(state: state, action: action)

        case SearchEngineSelectionActionType.didTapSearchEngine,
            SearchEngineSelectionMiddlewareActionType.didClearAlternativeSearchEngine:
            return handleSearchEngineSelectionAction(state: state, action: action)

        default:
            return defaultState(from: state)
        }
    }

    @MainActor
    private static func handleDidLoadToolbars(state: Self,
                                              action: ToolbarMiddlewareModernAction,
                                              configuration: ToolbarLoadConfiguration,
                                              windowUUID: WindowUUID) -> ToolbarState {
        let position = addressToolbarPositionFromSearchBarPosition(configuration.toolbarPosition)

        return state
            .copy(toolbarPosition: position)
            .copy(toolbarLayout: configuration.toolbarLayout)
            .copy(tabTrayButtonStyle: configuration.tabTrayButtonStyle)
            .copy(addressToolbar: AddressBarState.reducer.modernReducer(state.addressToolbar,
                                                                        action,
                                                                        windowUUID))
            .copy(navigationToolbar: NavigationBarState.reducer.modernReducer(state.navigationToolbar,
                                                                              action,
                                                                              windowUUID))
            .copy(isTranslucent: configuration.isTranslucent)
            .copy(isTranslationsEnabled: configuration.isTranslationsEnabled)
    }

    // Both actions carry the page's scroll offset; only whether it is past the top matters.
    @MainActor
    private static func handleScrollOffsetChanged(state: Self, action: Action) -> ToolbarState {
        let scrollOffset = (action as? GeneralBrowserMiddlewareAction)?.scrollOffset
            ?? (action as? ToolbarMiddlewareAction)?.scrollOffset
        guard let scrollOffset else { return defaultState(from: state) }

        return state.copy(isScrolled: scrollOffset.y > 0)
    }

    @MainActor
    private static func handleToolbarUpdates(state: Self, action: Action) -> ToolbarState {
        // Both `ToolbarAction` (lifecycle) and `TranslationsAction` (translation events) reach this
        // handler — translation actions carry only `isTranslationsEnabled` + payload, so every other
        // ToolbarAction-only field falls back to state when the action is not a `ToolbarAction`.
        let toolbarAction = action as? ToolbarAction
        let translationsAction = action as? TranslationsAction
        let actionIsTranslationsEnabled = toolbarAction?.isTranslationsEnabled ?? translationsAction?.isTranslationsEnabled

        return state
            .copy(isPrivateMode: toolbarAction?.isPrivate ?? state.isPrivateMode)
            .copy(addressToolbar: AddressBarState.reducer.legacyReducer(state.addressToolbar, action))
            .copy(navigationToolbar: NavigationBarState.reducer.legacyReducer(state.navigationToolbar, action))
            .copy(isShowingNavigationToolbar: toolbarAction?.isShowingNavigationToolbar ?? state.isShowingNavigationToolbar)
            .copy(canGoBack: toolbarAction?.canGoBack ?? state.canGoBack)
            .copy(canGoForward: toolbarAction?.canGoForward ?? state.canGoForward)
            .copy(isTranslationsEnabled: actionIsTranslationsEnabled ?? state.isTranslationsEnabled)
    }

    @MainActor
    private static func handleShowToast(state: Self, action: Action) -> ToolbarState {
        guard let browserAction = action as? GeneralBrowserAction,
              browserAction.toastType == .shakeToSummarizeNotAvailable
        else { return defaultState(from: state) }

        // Update to use isAddressBarMinimized so the address bar is shown and the toast isn't presented a minimized bar.
        return state
            .copy(isAddressBarMinimized: false)
    }

    @MainActor
    private static func handleSearchEngineSelectionAction(state: Self, action: Action) -> ToolbarState {
        guard let searchEngineSelectionAction = action as? SearchEngineSelectionAction else {
            return defaultState(from: state)
        }

        return state
            .copy(addressToolbar: AddressBarState.reducer.legacyReducer(state.addressToolbar, searchEngineSelectionAction))
            .copy(navigationToolbar: NavigationBarState.reducer
                .legacyReducer(state.navigationToolbar, searchEngineSelectionAction))
    }

    private static func addressToolbarPositionFromSearchBarPosition(_ position: SearchBarPosition)
    -> AddressToolbarPosition {
        switch position {
        case .top: return .top
        case .bottom: return .bottom
        }
    }

    static func defaultState(from state: ToolbarState) -> ToolbarState {
        return ToolbarState(windowUUID: state.windowUUID,
                            toolbarPosition: state.toolbarPosition,
                            toolbarLayout: state.toolbarLayout,
                            tabTrayButtonStyle: state.tabTrayButtonStyle,
                            isPrivateMode: state.isPrivateMode,
                            addressToolbar: state.addressToolbar,
                            navigationToolbar: state.navigationToolbar,
                            isShowingNavigationToolbar: state.isShowingNavigationToolbar,
                            isShowingTopTabs: state.isShowingTopTabs,
                            canGoBack: state.canGoBack,
                            canGoForward: state.canGoForward,
                            numberOfTabs: state.numberOfTabs,
                            showMenuWarningBadge: state.showMenuWarningBadge,
                            canShowNavigationHint: state.canShowNavigationHint,
                            shouldAnimate: state.shouldAnimate,
                            isTranslucent: state.isTranslucent,
                            isTranslationsEnabled: state.isTranslationsEnabled,
                            previousTabScreenshot: state.previousTabScreenshot,
                            nextTabScreenshot: state.nextTabScreenshot,
                            isAddressBarMinimized: state.isAddressBarMinimized,
                            isAccessoryViewVisible: state.isAccessoryViewVisible,
                            isScrolled: state.isScrolled)
    }
}
