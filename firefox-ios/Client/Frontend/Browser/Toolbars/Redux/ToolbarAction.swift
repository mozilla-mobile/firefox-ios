// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import ToolbarKit

struct ToolbarAction: Action {
    let windowUUID: WindowUUID
    let actionType: ActionType
    let url: URL?
    let searchTerm: String?
    let isPrivate: Bool?
    let isShowingNavigationToolbar: Bool?
    let canGoBack: Bool?
    let canGoForward: Bool?
    let hasOnlySecureContent: Bool?
    let isWebsiteMode: Bool?
    let safeListedURLImageName: String?
    let isTranslationsEnabled: Bool?
    let translationConfiguration: TranslationConfiguration?

    init(url: URL? = nil,
         searchTerm: String? = nil,
         isPrivate: Bool? = nil,
         isShowingNavigationToolbar: Bool? = nil,
         canGoBack: Bool? = nil,
         canGoForward: Bool? = nil,
         hasOnlySecureContent: Bool? = nil,
         isWebsiteMode: Bool? = nil,
         safeListedURLImageName: String? = nil,
         shouldShowKeyboard: Bool? = nil,
         isTranslationsEnabled: Bool? = nil,
         translationConfiguration: TranslationConfiguration? = nil,
         windowUUID: WindowUUID,
         actionType: ActionType) {
        self.windowUUID = windowUUID
        self.actionType = actionType
        self.url = url
        self.searchTerm = searchTerm
        self.isPrivate = isPrivate
        self.isShowingNavigationToolbar = isShowingNavigationToolbar
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.hasOnlySecureContent = hasOnlySecureContent
        self.isWebsiteMode = isWebsiteMode
        self.safeListedURLImageName = safeListedURLImageName
        self.isTranslationsEnabled = isTranslationsEnabled
        self.translationConfiguration = translationConfiguration
    }
}

enum ToolbarModernAction: ModernAction {
    /// The user scrolled the page. `true` collapses the toolbar to the pill as the page
    /// scrolls down; `false` restores it when scrolling back up.
    case userDidScroll(minimizeAddressBar: Bool)

    /// A web form's keyboard accessory view's visibility changed. Becoming visible also minimizes
    /// the address bar. Restore address bar remains in `keyboardDidHide` so a scroll-minimized bar isn't force-reopened.
    case accessoryViewVisibilityChanged(isVisible: Bool)

    /// The keyboard was dismissed. Dispatched to restore the address bar after it was minimized by
    /// `accessoryViewVisibilityChanged`.
    case keyboardDidHide

    /// Action fired when the keyboard state changes specifically whether
    /// the address bar's keyboard should be shown while editing. shouldShow is `false` when the
    /// keyboard hides (or a search engine is selected) while isEditing. `true` when the keyboard
    /// genuinely finishes presenting while still editing. Also restores `shouldShowKeyboard` after it
    /// was set to `false` by a path that doesn't fully leave overlay mode
    case didKeyboardRequestChange(shouldShow: Bool)

    /// The user left address bar editing. `url` is the committed website to restore,
    /// or `nil` to keep the address bar's current URL.
    case cancelEdit(url: URL?)

    /// Sets the address bar's search term and puts it into editing mode with the keyboard shown. Sent when
    /// the user pastes into the address bar, and when search suggestions highlight or append a row's text.
    case searchTermDidSet(searchTerm: String?)

    /// The number of tabs in the window changed.
    case numberOfTabsChanged(count: Int)

    /// Enables or disables address bar animations. Disabled by the tab tray and tab swipes, and stays
    /// disabled until a non-homepage URL change or the next edit session re-enables it.
    case animationStateChanged(shouldAnimate: Bool)

    /// The toolbar blur preference changed, for example when Reduce Transparency is toggled.
    case translucencyDidChange(isTranslucent: Bool)

    /// The page's secure content status changed. `isWebsiteMode` is `false` for reader mode pages,
    /// where the lock icon isn't shown. The lock icon itself is derived from these in the Lens.
    case lockIconChanged(hasOnlySecureContent: Bool, isWebsiteMode: Bool)

    /// The page's loading state changed. Drives the reload/stop button and the share and translate
    /// icons' enabled state. Also sent with `false` when the user taps stop, since stopping doesn't
    /// always update the web view's own loading state.
    case websiteLoadingStateDidChange(isLoading: Bool)

    /// The address bar was moved to the top or bottom of the screen.
    case toolbarPositionChanged(position: SearchBarPosition)

    /// The trait collection changed, which can change whether the navigation toolbar and the top tabs are shown.
    case traitCollectionDidChange(isShowingNavigationToolbar: Bool, isShowingTopTabs: Bool)

    /// The menu button's warning badge changed, for example when the account needs the user's attention.
    case showMenuWarningBadge(isShown: Bool)

    /// Whether the navigation contextual hint can be shown. Enabled by a double tap on a navigation button,
    /// and disabled once the hint is dismissed.
    case navigationHintAvailabilityChanged(canShow: Bool)

    /// The screenshots of the tabs next to the selected tab were loaded, used for the tab swipe preview.
    case didSetTabScreenshot(previousTabScreenshot: UIImage?, nextTabScreenshot: UIImage?)

    /// The text in the address bar changed while editing. Sent on the first edit of an editing session and
    /// whenever `isEmpty` differs from the current state, not on every keystroke.
    case searchTermDidChange(isEmpty: Bool)

    /// The user started editing the address bar, for example by tapping it or the search button, or when a new
    /// tab focuses it. `searchTerm` sets the text, and for nil the current search term or URL is used. Restores a
    /// minimized address bar, re-enables address bar animations and hides the homepage search bar.
    case didStartEditingUrl(searchTerm: String?)

    /// The user tapped the address bar's clear button. Clears the stored search term and leaves the
    /// address bar editing with an empty search.
    case searchTermDidClear

    /// The selected tab's back or forward availability changed. Each value is `nil` when it did not change,
    /// so the state keeps its current value for it.
    case backForwardButtonStateChanged(canGoBack: Bool?, canGoForward: Bool?)

    /// Whether the selected page can be summarized changed.
    case canSummarizeDidChange(canSummarize: Bool)

    /// The reader mode state of the selected tab changed.
    case readerModeStateDidChange(readerModeState: ReaderModeState)

    /// The user picked a different middle button for the navigation toolbar in the address bar settings.
    case navigationMiddleButtonDidChange(middleButton: NavigationBarMiddleButtonType)

    /// The URL configuration did change. Clears the search term and updates the
    /// address bar and navigation state from the tab. Optional values in the configuration are `nil` when they
    /// did not change, so the state keeps its current value for them.
    case urlDidChange(configuration: URLDidChangeConfiguration)
}

enum ToolbarActionType: ActionType {
}

struct ToolbarMiddlewareAction: Action {
    let windowUUID: WindowUUID
    let actionType: ActionType
    let buttonType: ToolbarActionConfiguration.ActionType?
    let buttonTapped: UIButton?
    let gestureType: ToolbarButtonGesture?
    let scrollOffset: CGPoint?
    let isGoogleLensEnabled: Bool?

    init(buttonType: ToolbarActionConfiguration.ActionType? = nil,
         buttonTapped: UIButton? = nil,
         gestureType: ToolbarButtonGesture? = nil,
         scrollOffset: CGPoint? = nil,
         isGoogleLensEnabled: Bool? = nil,
         windowUUID: WindowUUID,
         actionType: ActionType) {
        self.windowUUID = windowUUID
        self.actionType = actionType
        self.buttonType = buttonType
        self.buttonTapped = buttonTapped
        self.gestureType = gestureType
        self.scrollOffset = scrollOffset
        self.isGoogleLensEnabled = isGoogleLensEnabled
    }
}

enum ToolbarMiddlewareActionType: ActionType {
    case didTapButton
    case customA11yAction
    case googleLensAvailabilityDidChange
    case didClearSearch
    case didStartDragInteraction
    case didSwipeToOpenTabTray
    case loadSummaryState
}

enum ToolbarMiddlewareModernAction: ModernAction {
    /// The browser finished loading. Carries the initial configuration used to set up the toolbar state.
    case didLoadToolbars(configuration: ToolbarLoadConfiguration)
}

// MARK: ModernAction Payload Types
struct ToolbarLoadConfiguration {
    let toolbarPosition: SearchBarPosition
    let toolbarLayout: ToolbarLayoutStyle
    let tabTrayButtonStyle: TabTrayButtonStyle
    let isTranslucent: Bool
    let middleButton: NavigationBarMiddleButtonType
    let isTranslationsEnabled: Bool
    let isNovaDesignEnabled: Bool
}

struct URLDidChangeConfiguration {
    let url: URL?
    let isPrivate: Bool
    // Taken from toolbarHelper could be use in middleware?
    let isShowingNavigationToolbar: Bool?
    let canGoBack: Bool
    let canGoForward: Bool
    let hasOnlySecureContent: Bool?
    let scrollOffset: CGPoint
    let safeListedURLImageName: String?
    let isWebsiteMode: Bool?
    /// Authoritative when set, since it carries the originating tab's persisted state. Keeps the current value when `nil`.
    let translationConfiguration: TranslationConfiguration?

    init(url: URL?,
         isPrivate: Bool,
         isShowingNavigationToolbar: Bool? = nil,
         canGoBack: Bool? = nil,
         canGoForward: Bool? = nil,
         hasOnlySecureContent: Bool? = nil,
         scrollOffset: CGPoint,
         safeListedURLImageName: String? = nil,
         isWebsiteMode: Bool? = nil,
         translationConfiguration: TranslationConfiguration? = nil) {
        self.url = url
        self.isPrivate = isPrivate
        self.isShowingNavigationToolbar = isShowingNavigationToolbar
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.hasOnlySecureContent = hasOnlySecureContent
        self.scrollOffset = scrollOffset
        self.safeListedURLImageName = safeListedURLImageName
        self.isWebsiteMode = isWebsiteMode
        self.translationConfiguration = translationConfiguration
    }
}
