// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Photos
import UIKit
import WebKit
import Shared
import Storage
import MobileCoreServices
import Common
import Redux
import WebEngine
import WidgetKit
import SummarizeKit
import ActivityKit
import Glean
import QuickAnswersKit

import class Account.RustFirefoxAccounts
import class MozillaAppServices.BookmarkFolderData
import class MozillaAppServices.BookmarkItemData
import struct MozillaAppServices.Login
import enum MozillaAppServices.BookmarkRoots
import struct MozillaAppServices.VisitObservation
import enum MozillaAppServices.VisitType

class BrowserViewController: UIViewController,
                             SearchBarLocationProvider,
                             Themeable,
                             Notifiable,
                             LibraryPanelDelegate,
                             RecentlyClosedPanelDelegate,
                             StoreSubscriber,
                             BrowserFrameInfoProvider,
                             NavigationToolbarContainerDelegate,
                             AddressToolbarContainerDelegate,
                             BookmarksHandlerDelegate,
                             FeatureFlaggable,
                             UserFeaturePreferenceProvider,
                             CanRemoveQuickActionBookmark,
                             BrowserStatusBarScrollDelegate,
                             LegacyTabScrollController.Delegate,
                             SearchEngineDelegate {
    enum UX {
        static let showHeaderTapAreaHeight: CGFloat = 32
        static let downloadToastDelay = DispatchTimeInterval.milliseconds(500)
        static let downloadToastDuration = DispatchTimeInterval.seconds(5)
        static let minimalHeaderOffset: CGFloat = 14
    }

    /// Describes the state of the current search session. This state is used
    /// to record search engagement and abandonment telemetry.
    enum SearchSessionState {
        /// The user is currently searching. The URL bar's text field
        /// is focused, but the search controller may be hidden if the
        /// text field is empty.
        case active

        /// The user completed their search by navigating to a destination,
        /// either by tapping on a suggestion, or by entering a search term
        /// or a URL.
        case engaged

        /// The user abandoned their search by dismissing the URL bar.
        case abandoned
    }

    typealias SubscriberStateType = BrowserViewControllerLens

    private let KVOs: [KVOConstants] = [
        .estimatedProgress,
        .loading,
        .canGoBack,
        .canGoForward,
        .URL,
        .title,
        .hasOnlySecureContent
    ]

    weak var browserDelegate: BrowserDelegate?
    weak var navigationHandler: BrowserNavigationHandler?

    nonisolated let windowUUID: WindowUUID
    var currentWindowUUID: UUID? { return windowUUID }
    var observedWebViews = WeakList<WKWebView>()

    var themeManager: ThemeManager
    var notificationCenter: NotificationProtocol
    var themeListenerCancellable: Any?
    nonisolated let logger: Logger
    var zoomManager: ZoomPageManager
    let documentLogger: DocumentLogger
    var downloadHelper: DownloadHelper?
    private let urlFormatter: URLFormatter

    // MARK: Optional UI elements

    var topTabsViewController: TopTabsViewController?
    var tabTrayViewController: TabTrayController?
    var clipboardBarDisplayHandler: ClipboardBarDisplayHandler?
    var readerModeBar: ReaderModeBarView?
    var searchController: SearchViewController?
    /// Bottom constraint of `searchController.view`. The anchor it targets depends on the search bar
    /// position (`overKeyboardContainer.top` for bottom bar, `view.bottom` for top bar)
    private var searchControllerBottomConstraint: NSLayoutConstraint?
    /// Top constraint of `searchController.view`. The anchor it targets depends on the search bar
    /// position (`view.top` for bottom bar, `header.bottom` for top bar)
    private var searchControllerTopConstraint: NSLayoutConstraint?
    var searchSessionState: SearchSessionState?
    /// The SAP to associate with the next address bar search, for search-config-v3.
    /// Set when a widget search opens the address bar (cleared when editing session ends)
    private var pendingSearchAccessPoint: SearchAccessPoint?
    var searchLoader: SearchLoader?
    var iOS15FindInPageBar: FindInPageBar? /* TODO: Remove once we drop iOS 15 support */
    var zoomPageBar: ZoomPageBar?
    var tabSwipeGestureHandler: TabSwipeGestureHandler?
    var microsurvey: MicrosurveyPromptView?
    var autoTranslatePrompt: AutoTranslatePromptView?
    // TODO: FXIOS-14347 Remove this property as part of cleaning up the toolbar performance
    var keyboardBackdrop: UIView?
    var pendingToast: Toast? // A toast that might be waiting for BVC to appear before displaying
    var downloadToast: DownloadToast? // A toast that is showing the combined download progress
    var downloadProgressManager: DownloadProgressManager?
    let tabsPanelTelemetry: TabsPanelTelemetry
    let toolbarTelemetry: ToolbarTelemetry
    let vpnTelemetry: VPNClientTelemetry
    let recordVisitManager: RecordVisitObserving
    let relayController: RelayControllerProtocol
    private var _downloadLiveActivityWrapper: Any?

    @available(iOS 17, *)
    var downloadLiveActivityWrapper: DownloadLiveActivityWrapper? {
        get {
            return _downloadLiveActivityWrapper as? DownloadLiveActivityWrapper
        } set(newValue) {
            _downloadLiveActivityWrapper = newValue
        }
    }

    // popover rotation handling
    var displayedPopoverController: UIViewController?
    var updateDisplayedPopoverProperties: (() -> Void)?
    lazy var screenshotHelper = ScreenshotHelper(controller: self)

    // MARK: Lazy loading UI elements
    private var documentLoadingView: TemporaryDocumentLoadingView?
    private var quickAnswersReturnPillPresenter: QuickAnswersReturnPillPresenter?

    /// Set on background if the VPN is running
    private var vpnStatusPillBackgroundDate: Date?
    private lazy var vpnStatusPillPresenter = VPNStatusPillPresenter(topAnchorView: header) { [weak self] in
        self?.navigationHandler?.presentVPNSettings()
    }

    private var quickAnswersReturnPillLayoutContext: QuickAnswersReturnPillPresenter.LayoutContext {
        let isMinimized = store.state.componentState(
            ToolbarState.self,
            for: .toolbar,
            window: windowUUID
        )?.isAddressBarMinimized == true
        return QuickAnswersReturnPillPresenter.LayoutContext(
            isMinimized: isMinimized,
            isBottomSearchBar: isBottomSearchBar,
            locationCapsuleFrame: addressToolbarContainer.locationCapsuleFrame(in: view)
        )
    }
    private(set) lazy var mailtoLinkHandler = MailtoLinkHandler()
    private lazy var statusBarOverlay: StatusBarOverlay = .build { view in
        view.accessibilityIdentifier = AccessibilityIdentifiers.Browser.statusBarOverlay
    }
    private(set) lazy var addressToolbarContainer: AddressToolbarContainer = .build(nil, {
        AddressToolbarContainer(toolbarHelper: self.toolbarHelper)
    })
    private(set) lazy var readerModeCache: ReaderModeCache = DiskReaderModeCache.shared
    private(set) lazy var overlayManager: OverlayModeManager = DefaultOverlayModeManager()

    // Header stack view can contain the top url bar, top reader mode, top ZoomPageBar
    private(set) lazy var header: BaseAlphaStackView = .build { view in
        view.accessibilityIdentifier = AccessibilityIdentifiers.Browser.headerContainer
    }

    // OverKeyboardContainer stack view contains
    // the bottom reader mode, the bottom url bar and the ZoomPageBar
    private(set) lazy var overKeyboardContainer: BaseAlphaStackView = .build { view in
        view.accessibilityIdentifier = AccessibilityIdentifiers.Browser.overKeyboardContainer
    }

    // Constraints used to show/hide toolbars
    var headerTopConstraint: NSLayoutConstraint?
    var overKeyboardContainerConstraint: NSLayoutConstraint?
    var bottomContainerConstraint: NSLayoutConstraint?
    var topTouchAreaHeightConstraint: NSLayoutConstraint?
    private var contentContainerTopConstraint: NSLayoutConstraint?
    private var isContentContainerPinnedToScreenTop: Bool?

    // Overlay dimming view for private mode
    private lazy var privateModeDimmingView: UIView = .build { view in
        view.backgroundColor = self.currentTheme().colors.layerScrim
        view.accessibilityIdentifier = AccessibilityIdentifiers.PrivateMode.dimmingView
    }

    // BottomContainer stack view contains toolbar
    lazy var bottomContainer: BaseAlphaStackView = .build { view in
        view.accessibilityIdentifier = AccessibilityIdentifiers.Browser.bottomContainer
    }

    // Alert content that appears on top of the content
    // ex: Find In Page, SnackBar from LoginsHelper
    private(set) lazy var bottomContentStackView: BaseAlphaStackView = .build { stackview in
        stackview.isClearBackground = true
        stackview.accessibilityIdentifier = AccessibilityIdentifiers.Browser.bottomContentStackView
    }

    // The content container contains the homepage, error page or webview. Embedded by the coordinator.
    private(set) lazy var contentContainer: ContentContainer = .build { view in
        view.accessibilityIdentifier = AccessibilityIdentifiers.Browser.contentContainer
    }

    // A view for displaying a preview of the web page.
    private lazy var webPagePreview: TabWebViewPreview = .build {
        $0.isHidden = true
    }

    private lazy var swipeUpTabWebViewPreview: SwipeUpTabWebViewPreview = {
        let view = SwipeUpTabWebViewPreview(
            frame: .zero,
            swipeGestureFeatureFlagProvider: swipeGestureFeatureFlagProvider
        )
        view.translatesAutoresizingMaskIntoConstraints = false
        view.alpha = 0.0
        return view
    }()

    private lazy var swipeUpTabWebViewPreviewGestureHandler = SwipeUpTabPreviewGestureHandler(
        tabPreview: swipeUpTabWebViewPreview,
        bottomBlurView: bottomBlurView,
        topBlurView: topBlurView,
        screenshotHelper: screenshotHelper,
        tabManager: tabManager,
        themeManager: themeManager,
        windowUUID: windowUUID,
        swipeGestureFeatureFlagProvider: swipeGestureFeatureFlagProvider
    )

    private lazy var topTouchArea: UIButton = .build { topTouchArea in
        topTouchArea.isAccessibilityElement = false
        topTouchArea.addTarget(self, action: #selector(self.tappedTopArea), for: .touchUpInside)
    }

    private(set) lazy var scrollController: TabScrollHandlerProtocol = {
        if isTabScrollRefactoringEnabled {
            return TabScrollHandler(windowUUID: windowUUID, delegate: self)
        } else {
            return LegacyTabScrollController(windowUUID: windowUUID, delegate: self)
        }
    }()

    var toolbarAnimator: ToolbarAnimator?

    // Window helper used for displaying an opaque background for private tabs.
    private lazy var privacyWindowHelper = PrivacyWindowHelper()

    private lazy var navigationToolbarContainer: NavigationToolbarContainer = .build { view in
        view.windowUUID = self.windowUUID
    }

    private lazy var effect: some UIVisualEffect = {
        if #available(iOS 26, *), !DeviceInfo.isRunningLiquidGlassEarlyBeta {
            return UIGlassEffect(style: .regular)
        } else {
            return UIBlurEffect(style: .systemUltraThinMaterial)
        }
    }()

    // MARK: Blur views for translucent toolbars
    lazy var topBlurView: UIVisualEffectView = .build { view in
        view.effect = self.effect
        view.accessibilityIdentifier = AccessibilityIdentifiers.Browser.topBlurView
    }

    lazy var bottomBlurView: UIVisualEffectView = .build { view in
        view.effect = self.effect
        view.accessibilityIdentifier = AccessibilityIdentifiers.Browser.bottomBlurView
    }

    // background view is placed behind content view so view scrolled to top or bottom shows
    // correct background for translucent toolbars
    private let backgroundView: UIView = .build()
    // Match the page beneath the vertical status area without changing the themed browser background.
    private let verticalBarBackgroundView: UIView = .build { view in
        view.isUserInteractionEnabled = false
        view.isHidden = true
    }
    private var verticalBarBackgroundObservation: NSKeyValueObservation?
    private weak var observedVerticalBarWebView: WKWebView?

    private var shouldUseVerticalBarBackground: Bool {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            return traitCollection.verticalBarEdge != .unspecified
        }
        #endif
        return false
    }

    // MARK: Contextual Hints

    var navigationHintDoubleTapTimer: Timer?
    var googleLensTipObservationTask: Task<Void, Never>?

    /// Outstanding wait for the account manager before the pairing modal can present.
    private var pairingWaitToken: ActionToken?
    weak var googleLensTipViewController: UIViewController?
    private(set) lazy var navigationContextHintVC: ContextualHintViewController = {
        let navigationViewProvider = ContextualHintViewProvider(forHintType: .navigation, with: profile)
        return ContextualHintViewController(with: navigationViewProvider, windowUUID: windowUUID)
    }()

    private(set) lazy var relayMaskContextHintVC: ContextualHintViewController = {
        let relayProvider = ContextualHintViewProvider(forHintType: .relay, with: profile)
        return ContextualHintViewController(with: relayProvider, windowUUID: windowUUID)
    }()

    private(set) lazy var summarizeToolbarEntryContextHintVC: ContextualHintViewController = {
        let summarizeViewProvider = ContextualHintViewProvider(forHintType: .summarizeToolbarEntry, with: profile)
        return ContextualHintViewController(with: summarizeViewProvider, windowUUID: windowUUID)
    }()

    // MARK: Telemetry Variables

    private(set) lazy var searchTelemetry = SearchTelemetry(tabManager: tabManager,
                                                            searchEnginesManager: searchEnginesManager)
    private(set) lazy var webviewTelemetry = WebViewLoadMeasurementTelemetry()
    private(set) lazy var tabsTelemetry = TabsTelemetry()

    private let appStartupTelemetry: AppStartupTelemetry

    // location label actions
    var pasteGoAction: AccessibleAction?
    var pasteAction: AccessibleAction?
    var copyAddressAction: AccessibleAction?

    // MARK: Feature flags

    private var swipeGestureFeatureFlagProvider: SwipeGestureFeatureFlagProvider

    private var isTabTrayUIExperimentsEnabled: Bool {
        let featureFlagStatus = featureFlagsProvider.isEnabled(.tabTrayUIExperiments)
        return featureFlagStatus && UIDevice.current.userInterfaceIdiom != .pad
    }

    var isUnifiedSearchEnabled: Bool {
        return featureFlagsProvider.isEnabled(.unifiedSearch)
    }

    var isSwipingTabsEnabled: Bool {
        return toolbarHelper.isSwipingTabsEnabled
    }

    var isDeeplinkOptimizationRefactorEnabled: Bool {
        return featureFlagsProvider.isEnabled(.deeplinkOptimizationRefactor)
    }

    var isHomepageSearchBarEnabled: Bool {
        return featureFlagsProvider.isEnabled(.homepageAnimatedCenterSearchBar)
    }

    private var isHomepageSearchBarReplacingAddressBar: Bool {
        return isHomepageSearchBarEnabled && !isBottomSearchBar
    }

    var isSummarizerToolbarFeatureEnabled: Bool {
        return summarizerNimbusUtils.isToolbarButtonEnabled
    }

    var isTabScrollRefactoringEnabled: Bool {
        return featureFlagsProvider.isEnabled(.tabScrollRefactorFeature)
    }

    private var isRecentOrTrendingSearchEnabled: Bool {
        let isTrendingSearchEnabled = featureFlagsProvider.isEnabled(.trendingSearches)
        let isRecentSearchEnabled = featureFlagsProvider.isEnabled(.recentSearches)
        return isTrendingSearchEnabled || isRecentSearchEnabled
    }

    private var isRecentSearchEnabled: Bool {
        return featureFlagsProvider.isEnabled(.recentSearches)
    }

    var isAppStoreReviewTriggerEnabled: Bool {
        return featureFlagsProvider.isEnabled(.improvedAppStoreReviewTriggerFeature)
    }

    // MARK: Computed vars

    lazy var isBottomSearchBar: Bool = {
        return searchBarPosition == .bottom
    }()

    var topTabsVisible: Bool {
        return topTabsViewController != nil
    }

    var tabTrayAnimationSourceFrame: CGRect {
        swipeUpTabWebViewPreviewGestureHandler.tabAnimationSourceFrame
    }

    var tabTrayAnimationCornerRadius: CGFloat {
        swipeUpTabWebViewPreviewGestureHandler.tabAnimationSourceCornerRadius
    }

    var isSwipeUpTabPreviewActive: Bool {
        swipeUpTabWebViewPreviewGestureHandler.isTabPreviewActive
    }

    private var isHomepagePinnedHeaderEnabled: Bool {
        featureFlagsProvider.isEnabled(.homepagePinnedHeader) && featureFlagsProvider.isEnabled(.homepageStoryCategories)
    }

    private var shouldPinContentContainerToScreenTop: Bool {
        isHomepagePinnedHeaderEnabled
        && contentContainer.hasHomepage
        && header.arrangedSubviews.isEmpty
    }

    /// If find in page is on we skip pushing the above keyboard container to mimic
    /// what happens on the newer system find in page bar where no spacer is added,
    /// the address bar is covered, and the bar follows the keyboard.
    private var shouldPushAboveKeyboardContainer: Bool {
        return isBottomSearchBar && tabManager.selectedTab?.isFindInPageMode != true
    }

    /// The anchor `searchController.view`'s bottom is pinned to, based on the current search bar position.
    /// - Bottom search bar: `overKeyboardContainer.top`, which sits above the keyboard.
    /// - Top search bar: `view.bottom`, so the search view fills the screen
    private var searchControllerBottomAnchor: NSLayoutYAxisAnchor {
        return isBottomSearchBar ? overKeyboardContainer.topAnchor : view.bottomAnchor
    }

    /// The anchor `searchController.view`'s top is pinned to, based on the current search bar position.
    /// - Bottom search bar: `view.top`, so the suggestions also cover the status bar and the content
    ///   behind them (e.g. homepage shortcuts) doesn't show through above them.
    /// - Top search bar: `header.bottom`, below the address bar
    private var searchControllerTopAnchor: NSLayoutYAxisAnchor {
        return isBottomSearchBar ? view.topAnchor : header.bottomAnchor
    }

    // MARK: Data management

    let profile: Profile
    let tabManager: TabManager
    var googleLensSearches = [TabUUID: GoogleLensSearchState]()
    let googleLensTelemetry: GoogleLensTelemetry
    /// The origin captured when a web context menu was shown, kept until its matching dismiss is
    /// reported. `ContextMenuHelper.elements` can be overwritten by the JS bridge while a menu is open,
    /// so `dismissed` telemetry must reuse this instead of re-deriving it from that mutable state. See FXIOS-14918.
    var pendingContextMenuTelemetry: (url: URL, origin: ContextMenuTelemetry.OriginExtra)?
    let contextMenuTelemetry: ContextMenuTelemetry
    let crashTracker: CrashTracker
    let ratingPromptManager: RatingPromptManager
    private(set) var browserViewControllerLens: BrowserViewControllerLens?
    var appAuthenticator: AppAuthenticationProtocol
    let searchEnginesManager: SearchEnginesManager
    private let summarizerNimbusUtils: SummarizerNimbusUtils
    private var keyboardState: KeyboardState?

    // Tracking navigation items to record history types.
    var ignoredNavigation = Set<WKNavigation>()
    var typedNavigation = [WKNavigation: VisitType]()

    // Keep track of allowed `URLRequest`s from `webView(_:decidePolicyFor:decisionHandler:)` so
    // that we can obtain the originating `URLRequest` when a `URLResponse` is received. This will
    // allow us to re-trigger the `URLRequest` if the user requests a file to be downloaded.
    var pendingRequests = [String: URLRequest]()

    // This is set when the user taps "Download Link" from the context menu. We then force a
    // download of the next request through the `WKNavigationDelegate` that matches this web view.
    weak var pendingDownloadWebView: WKWebView?
    let downloadQueue: DownloadQueue
    let userInitiatedQueue: DispatchQueueInterface
    private let mainQueue: DispatchQueueInterface

    private let bookmarksSaver: BookmarksSaver
    let bookmarksHandler: BookmarksHandler

    var newTabSettings: NewTabPage {
        return NewTabAccessors.getNewTabPage(profile.prefs)
    }

    private var keyboardPressesHandlerValue: Any?

    var toolbarHelper: ToolbarHelperInterface = ToolbarHelper()

    @available(iOS 13.4, *)
    func keyboardPressesHandler() -> KeyboardPressesHandler {
        if let existingHandler = keyboardPressesHandlerValue as? KeyboardPressesHandler {
            return existingHandler
        } else {
            let newHandler = KeyboardPressesHandler()
            keyboardPressesHandlerValue = newHandler
            return newHandler
        }
    }

    lazy var browserLayoutManager: BrowserViewControllerLayoutManager = {
        return BrowserViewControllerLayoutManager(
            parentView: view,
            headerView: header,
            bottomContainer: bottomContainer,
            overKeyboardContainer: overKeyboardContainer,
            bottomContentStackView: bottomContentStackView,
            navigationToolbarContainer: navigationToolbarContainer,
        )
    }()

    init(
        profile: Profile,
        tabManager: TabManager,
        themeManager: ThemeManager = AppContainer.shared.resolve(),
        notificationCenter: NotificationProtocol = NotificationCenter.default,
        downloadQueue: DownloadQueue = AppContainer.shared.resolve(),
        gleanWrapper: GleanWrapper = DefaultGleanWrapper(),
        appStartupTelemetry: AppStartupTelemetry = DefaultAppStartupTelemetry(),
        logger: Logger = DefaultLogger.shared,
        summarizerNimbusUtils: SummarizerNimbusUtils = DefaultSummarizerNimbusUtils(),
        documentLogger: DocumentLogger = AppContainer.shared.resolve(),
        appAuthenticator: AppAuthenticationProtocol = AppAuthenticator(),
        searchEnginesManager: SearchEnginesManager = AppContainer.shared.resolve(),
        userInitiatedQueue: DispatchQueueInterface = DispatchQueue.global(qos: .userInitiated),
        mainQueue: DispatchQueueInterface = DispatchQueue.main,
        recordVisitManager: RecordVisitObserving? = nil,
        urlFormatter: URLFormatter = DefaultURLFormatter()
    ) {
        self.summarizerNimbusUtils = summarizerNimbusUtils
        self.profile = profile
        self.tabManager = tabManager
        self.windowUUID = tabManager.windowUUID
        self.themeManager = themeManager
        self.notificationCenter = notificationCenter
        self.crashTracker = DefaultCrashTracker()
        self.ratingPromptManager = RatingPromptManager(prefs: profile.prefs, crashTracker: crashTracker)
        self.downloadQueue = downloadQueue
        self.appStartupTelemetry = appStartupTelemetry
        self.logger = logger
        self.documentLogger = documentLogger
        self.appAuthenticator = appAuthenticator
        self.searchEnginesManager = searchEnginesManager
        self.googleLensTelemetry = GoogleLensTelemetry(gleanWrapper: gleanWrapper)
        self.contextMenuTelemetry = ContextMenuTelemetry(gleanWrapper: gleanWrapper)
        self.bookmarksSaver = DefaultBookmarksSaver(profile: profile)
        self.bookmarksHandler = profile.places
        self.zoomManager = ZoomPageManager(windowUUID: tabManager.windowUUID)
        self.tabsPanelTelemetry = TabsPanelTelemetry(gleanWrapper: gleanWrapper, logger: logger)
        self.toolbarTelemetry = ToolbarTelemetry(gleanWrapper: gleanWrapper)
        self.vpnTelemetry = DefaultVPNTelemetry(gleanWrapper: gleanWrapper)
        self.userInitiatedQueue = userInitiatedQueue
        self.mainQueue = mainQueue
        self.urlFormatter = urlFormatter
        self.recordVisitManager = recordVisitManager ?? RecordVisitObservationManager(historyHandler: profile.places)
        self.relayController = (UIApplication.shared.delegate as? AppDelegate)?.relayController ?? RelayController()
        self.swipeGestureFeatureFlagProvider = SwipeGestureFeatureFlagProvider()

        super.init(nibName: nil, bundle: nil)
        didInit()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        // TODO: FXIOS-13097 This is a work around until we can leverage isolated deinits
        guard Thread.isMainThread else {
            assertionFailure("TabSwipeGestureHandler was not deallocated on the main thread. Observer was not removed")
            return
        }

        MainActor.assumeIsolated {
            logger.log("BVC deallocating (window: \(windowUUID))", level: .info, category: .lifecycle)
            unsubscribeFromRedux()
            stopObservingAllWebViews()
            googleLensTipObservationTask?.cancel()
            if let pairingWaitToken {
                AppEventQueue.cancelAction(token: pairingWaitToken)
            }
        }
    }

    override var prefersStatusBarHidden: Bool {
        // Hiding status bar in unfolded Duo lets have the minimized address bar smaller.
        // This UX behavior matches Safari
        return traitCollection.duoExpanded && !scrollController.isToolbarFullyExpanded
    }

    #if compiler(>=6.4)
    @available(iOS 27.1, *)
    override var preferredVerticalBarBehavior: UIVerticalBarBehavior {
        // `disabled` state forces the Duo's status bar to be laid out horizontally.
        return traitCollection.duoExpanded ? .disabled : .automatic
    }
    #endif

    override var preferredStatusBarStyle: UIStatusBarStyle {
        #if compiler(>=6.4)
        // For iPhone Duo we let the system style the status bar based on the content beneath.
        if #available(iOS 27.1, *), traitCollection.verticalBarEdge != .unspecified {
            return .default
        }
        #endif
        return switch currentTheme().type {
        case .dark, .nightMode, .privateMode:
                .lightContent
        case .light:
                .darkContent
        }
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .phone {
            return .allButUpsideDown
        } else {
            return .all
        }
    }

    private func didInit() {
        tabManager.addDelegate(self)
        tabManager.setNavigationDelegate(self)
        downloadQueue.addDelegate(self)
        self.searchEnginesManager.delegate = self
        let tabWindowUUID = tabManager.windowUUID
        AppEventQueue.wait(for: [.startupFlowComplete, .tabRestoration(tabWindowUUID)]) { [weak self] in
            ensureMainThread { [weak self] in
                // Ensure we call into didBecomeActive at least once during startup flow (if needed)
                guard !AppEventQueue.activityIsCompleted(.browserUpdatedForAppActivation(tabWindowUUID)) else { return }
                self?.browserDidBecomeActive()
            }
        }

        crashTracker.updateData()
        guard !isAppStoreReviewTriggerEnabled else { return }
        ratingPromptManager.showRatingPromptIfNeeded()
    }

    private func didAddPendingBlobDownloadToQueue() {
        pendingDownloadWebView = nil
    }

    /// If user manually opens the keyboard and presses undo, the app switches to the last
    /// open tab, and because of that we need to leave overlay state
    func didTapUndoCloseAllTabToast(notificationWindowUUID: WindowUUID?) {
        guard let notificationWindowUUID, windowUUID == notificationWindowUUID else { return }
        overlayManager.switchTab(shouldCancelLoading: true)
    }

    func didFinishAnnouncement(announcementText: String?) {
        if let announcementText {
            let saveSuccessMessage: String = .CreditCard.RememberCreditCard.CreditCardSaveSuccessToastMessage
            let updateSuccessMessage: String = .CreditCard.UpdateCreditCard.CreditCardUpdateSuccessToastMessage
            if announcementText == saveSuccessMessage || announcementText == updateSuccessMessage {
                UIAccessibility.post(
                    notification: .layoutChanged,
                    argument: self.tabManager.selectedTab?.currentWebView()
                )
            }
        }
    }

    func searchBarPositionDidChange(newSearchBarPosition: SearchBarPosition?) {
        guard let newSearchBarPosition else { return }
        // The position selected in settings is not applied when the layout can't show the bottom toolbar
        // (iPhone landscape, iPhone Duo expanded). It's kept as the user preference and applied once the
        // layout allows it, see `updateAddressToolbarContainerPosition`.
        let effectiveSearchBarPosition = toolbarHelper.effectiveSearchBarPosition(for: newSearchBarPosition,
                                                                                  traitCollection: traitCollection)

        isBottomSearchBar = effectiveSearchBarPosition == .bottom
        tabManager.selectedTab?.setFindInPage(isBottomSearchBar: isBottomSearchBar,
                                              doesFindInPageBarExist: iOS15FindInPageBar != nil)
        let newParent = isBottomSearchBar ? overKeyboardContainer : header

        addressToolbarContainer.progressBarAnchorView = nil
        addressToolbarContainer.removeFromParent()
        addressToolbarContainer.addToParent(parent: newParent, addToTop: !isBottomSearchBar)

        if isSwipingTabsEnabled {
            webPagePreview.invalidateScreenshotData()
        }

        if let readerModeBar = readerModeBar {
            readerModeBar.removeFromParent()
            readerModeBar.addToParent(parent: newParent, addToTop: isBottomSearchBar)
        }

        updateContentContainerTopConstraint()
        updateViewConstraints()
        updateHeaderConstraints()
        addressToolbarContainer.updateConstraints()
        updateMicrosurveyConstraints()
        updateAutoTranslatePromptConstraints()
        updateToolbarDisplay()
        updateQuickAnswersReturnPillLayout(animated: false)
        addOrUpdateMaskViewIfNeeded()

        store.dispatch(ToolbarModernAction.toolbarPositionChanged(position: effectiveSearchBarPosition),
                       forWindowUUID: windowUUID)
        updateSwipingTabs()

        searchController?.viewModel.updateBottomSearchBarState(isBottomSearchBar: isBottomSearchBar)
        updateSearchControllerConstraints()
    }

    private func updateToolbarDisplay(scrollOffset: CGFloat? = nil, shouldUpdateBlurViews: Bool = true) {
        // move views to the front so the address toolbar shadow doesn't get clipped
        if isBottomSearchBar {
            overKeyboardContainer.bringSubviewToFront(addressToolbarContainer)
            view.bringSubviewToFront(overKeyboardContainer)
        } else {
            header.bringSubviewToFront(addressToolbarContainer)
            view.bringSubviewToFront(header)
        }

        quickAnswersReturnPillPresenter?.bringPillToFront()
        vpnStatusPillPresenter.bringPillToFront()

        if shouldUpdateBlurViews {
            updateBlurViews(scrollOffset: scrollOffset)
        }
    }

    // MARK: - Translucency and blur helpers

    func updateBlurViews(scrollOffset: CGFloat? = nil) {
        updateQuickAnswersReturnPillLayout(animated: true)
        let theme = themeManager.getCurrentTheme(for: windowUUID)
        let isToolbarCollapsed = store.state.componentState(
            ToolbarState.self,
            for: .toolbar,
            window: windowUUID
        )?.isAddressBarMinimized == true

        guard toolbarHelper.shouldBlur() else {
            topBlurView.alpha = 0
            bottomBlurView.isHidden = true
            header.isClearBackground = false
            // With blur off this container paints the chrome behind a bottom address bar, except while
            // minimized — the remaining pill has to float over the page, not sit on an opaque band.
            overKeyboardContainer.isClearBackground = isToolbarCollapsed
            // Nothing else re-themes it while scrolling with blur off.
            overKeyboardContainer.applyTheme(theme: theme)
            bottomContainer.isClearBackground = false
            contentContainer.mask = nil
            return
        }

        let isKeyboardShowing = keyboardState != nil
        let isScrollAlphaZero = if #available(iOS 26.0, *) { isToolbarCollapsed } else { false }

        // Prevent homepage from showing behind the keyboard when content isn't scrollable.
        // Only clear background if content exceeds viewport height.
        let shouldClearBackground: Bool = {
            guard let webView = tabManager.selectedTab?.webView else { return false }
            return isScrollAlphaZero && webView.scrollView.contentSize.height > view.bounds.height
        }()

        header.isClearBackground = !isBottomSearchBar
        topBlurView.alpha = 1
        overKeyboardContainer.isClearBackground = !isKeyboardShowing || shouldClearBackground
        bottomContainer.isClearBackground = true
        bottomBlurView.isHidden = isScrollAlphaZero
        bottomContainer.isHidden = isScrollAlphaZero

        let views: [UIView] = [header, overKeyboardContainer, bottomContainer, statusBarOverlay]
        views.forEach {
            ($0 as? ThemeApplicable)?.applyTheme(theme: theme)
        }
    }

    // Adds or updates the mask for the content container that ensures the content is extending
    // under the toolbars but not leading and trailing (would show during swiping tabs)
    func addOrUpdateMaskViewIfNeeded() {
        guard toolbarHelper.shouldBlur() else { return }

        let frame = CGRect(x: 0,
                           y: -contentContainer.frame.origin.y,
                           width: view.frame.width,
                           height: view.frame.height)

        // if we already have a mask update the frame
        if let mask = contentContainer.mask {
            mask.frame = frame
        } else {
            let maskView = UIView(frame: frame)
            maskView.backgroundColor = .black
            contentContainer.mask = maskView
        }
    }

    func toolbarDisplayStateDidChange() {
        updateToolbarTranslucency()
        updateStatusBarVisibility()
    }

    /// Uses the laid out position, not the user preference: landscape and the expanded Duo move a bottom bar to the top.
    var isKeyboardShowingWithBottomAddressBar: Bool {
        return keyboardState != nil && isBottomSearchBar
    }

    func updateStatusBarVisibility() {
        UIView.animate(withDuration: 0.2) {
            self.setNeedsStatusBarAppearanceUpdate()
        }
    }

    /// Updates the toolbar's translucency effects.
    ///
    /// This method applies blur effects to the top and bottom toolbars and updates the content
    /// container's mask view to ensure proper visual effects during toolbar animations and state
    /// transitions. Only executes when the toolbar translucency refactor feature flag is enabled.
    func updateToolbarTranslucency() {
        updateBlurViews()
        addOrUpdateMaskViewIfNeeded()
    }

    fileprivate func appMenuBadgeUpdate() {
        let isActionNeeded = RustFirefoxAccounts.shared.isActionNeeded
        let showWarningBadge = isActionNeeded

        let shouldShowWarningBadge = store.state.componentState(
            ToolbarState.self,
            for: .toolbar,
            window: windowUUID
        )?.showMenuWarningBadge

        guard showWarningBadge != shouldShowWarningBadge else { return }

        store.dispatch(ToolbarModernAction.showMenuWarningBadge(isShown: showWarningBadge), forWindowUUID: windowUUID)
    }

    private func updateAddressToolbarContainerPosition(for traitCollection: UITraitCollection) {
        guard searchBarPosition == .bottom || traitCollection.duoExpanded else { return }

        let isNavToolbar = toolbarHelper.shouldShowNavigationToolbar(for: traitCollection)
        let newPosition: SearchBarPosition = isNavToolbar ? .bottom : .top
        let notificationObject = [PrefsKeys.FeatureFlags.SearchBarPosition: newPosition]

        notificationCenter.post(name: .SearchBarPositionDidChange, withObject: notificationObject)
    }

    func updateToolbarStateForTraitCollection(_ newCollection: UITraitCollection, shouldUpdateBlurViews: Bool = true) {
        let showNavToolbar = toolbarHelper.shouldShowNavigationToolbar(for: newCollection)
        let showTopTabs = toolbarHelper.shouldShowTabStrip(for: newCollection)

        if showNavToolbar {
            navigationToolbarContainer.isHidden = false
            navigationToolbarContainer.applyTheme(theme: currentTheme())
            updateTabCountUsingTabManager(self.tabManager)
        } else {
            navigationToolbarContainer.isHidden = true
        }

        updateToolbarStateTraitCollectionIfNecessary(newCollection)
        appMenuBadgeUpdate()
        updateTopTabs(showTopTabs: showTopTabs)
        updateToolbarDisplay(shouldUpdateBlurViews: shouldUpdateBlurViews)

        // update keyboard's related view constraints if is visible
        if keyboardState != nil {
            adjustBottomSearchBarForKeyboard()
        }
    }

    private func updateSwipingTabs() {
        guard isSwipingTabsEnabled else { return }

        if isBottomSearchBar,
           let toolbarState = store.state.componentState(ToolbarState.self, for: .toolbar, window: windowUUID),
           !toolbarState.addressToolbar.isEditing {
            tabSwipeGestureHandler?.enablePanGestureRecognizer()
            addressToolbarContainer.updateSkeletonAddressBarsVisibility(tabManager: tabManager)
        } else {
            tabSwipeGestureHandler?.disablePanGestureRecognizer()
            addressToolbarContainer.hideSkeletonBars()
        }
    }

    private func updateTopTabs(showTopTabs: Bool) {
        if showTopTabs, topTabsViewController == nil {
            setupTopTabsViewController()
            topTabsViewController?.applyTheme()
        } else if showTopTabs, topTabsViewController != nil {
            topTabsViewController?.applyTheme()
        } else {
            if let topTabsView = topTabsViewController?.view {
                addressToolbarContainer.progressBarAnchorView = nil
                header.removeArrangedView(topTabsView)
            }
            topTabsViewController?.removeFromParent()
            topTabsViewController = nil
        }
    }

    private var tabStripBelowAddressBar: UIView? {
        guard let tabStrip = topTabsViewController?.view,
              let addressIndex = header.arrangedSubviews.firstIndex(of: addressToolbarContainer),
              let stripIndex = header.arrangedSubviews.firstIndex(of: tabStrip),
              stripIndex > addressIndex
        else { return nil }
        return tabStrip
    }

    func dismissVisibleMenus() {
        displayedPopoverController?.dismiss(animated: true)
        if self.presentedViewController is PhotonActionSheet {
            self.presentedViewController?.dismiss(animated: true, completion: nil)
        }
    }

    func appDidEnterBackgroundNotification() {
        vpnStatusPillBackgroundDate = vpnStatusPillPresenter.isVPNRunning ? Date() : nil
        displayedPopoverController?.dismiss(animated: false) {
            self.updateDisplayedPopoverProperties = nil
            self.displayedPopoverController = nil
        }
        if self.presentedViewController is PhotonActionSheet {
            // Must not be animated: the app can suspend mid-transition, which leaves the sheet's
            // container view in the window swallowing all touches once we come back to foreground,
            // making the screen unresponsive.
            self.presentedViewController?.dismiss(animated: false)
        }

        // Formerly these calls were run during AppDelegate.didEnterBackground(), but we have
        // individual TabManager instances for each BVC, so we perform these here instead.
        tabManager.preserveTabs()
        logTelemetryForAppDidEnterBackground()
    }

    /// Remove KVO observers on terminate to prevent crashes during force-close.
    private func applicationWillTerminate() {
        stopObservingAllWebViews()
    }

    @objc
    func tappedTopArea() {
        scrollController.showToolbars(animated: true)
    }

    func sceneDidEnterBackgroundNotification(windowScene: UIWindowScene?) {
        // Ensure the notification is for the current window scene
        guard let currentWindowScene = view.window?.windowScene,
              let windowScene,
              currentWindowScene === windowScene else { return }
        guard canShowPrivacyWindow else { return }

        privacyWindowHelper.showWindow(windowScene: currentWindowScene, withThemedColor: currentTheme().colors.layer3)
    }

    func sceneDidActivateNotification() {
        privacyWindowHelper.removeWindow()
        discardKeyboardStateIfKeyboardIsGone()
    }

    /// The keyboard can be dismissed while the app is in the background without a hide notification
    /// reaching us, which would leave the keyboard spacer pushing the bottom address bar up the screen.
    private func discardKeyboardStateIfKeyboardIsGone() {
        guard keyboardState != nil, !containsFirstResponder(view.window ?? view) else { return }

        updateKeyboardState(nil)
        adjustBottomSearchBarForKeyboard()
        updateBottomContentStackViewConstraints()
    }

    private func containsFirstResponder(_ view: UIView) -> Bool {
        return view.isFirstResponder || view.subviews.contains { containsFirstResponder($0) }
    }

    func appWillResignActiveNotification() {
        // Dismiss any popovers that might be visible
        displayedPopoverController?.dismiss(animated: false) {
            self.updateDisplayedPopoverProperties = nil
            self.displayedPopoverController = nil
        }

        // No need to take a screenshot if a view is presented over the current tab
        // because a screenshot will already have been taken when we navigate away
        if let tab = tabManager.selectedTab, presentedViewController == nil {
            screenshotHelper.takeScreenshot(tab,
                                            windowUUID: windowUUID,
                                            screenshotBounds: CGRect(
                                                x: contentContainer.frame.origin.x,
                                                y: -contentContainer.frame.origin.y,
                                                width: view.frame.width,
                                                height: view.frame.height))
        }

        guard canShowPrivacyWindow else { return }
        privacyWindowHelper.showWindow(windowScene: view.window?.windowScene, withThemedColor: currentTheme().colors.layer3)
    }

    private var canShowPrivacyWindow: Bool {
        // Ensure the selected tab is private and determine if the privacy window can be shown.
        guard let privateTab = tabManager.selectedTab, privateTab.isPrivate else { return false }
        // Show privacy window if no view controller is presented
        // or if the presented view is a PhotonActionSheet.
        return self.presentedViewController == nil || presentedViewController is PhotonActionSheet
    }

    func appDidBecomeActiveNotification() {
        processAppleIntelligenceState()
        privacyWindowHelper.removeWindow()

        if let tab = tabManager.selectedTab, !tab.isFindInPageMode {
            // Re-show toolbar which might have been hidden during scrolling (prior to app moving into the background)
            scrollController.showToolbars(animated: false)
        }

        navigationHandler?.showTermsOfUse(context: .appBecameActive)
        browserDidBecomeActive()
    }

    private func processAppleIntelligenceState() {
        if #available(iOS 26, *) {
            AppleIntelligenceUtil().processAvailabilityState()
        }
    }

    func browserDidBecomeActive() {
        let uuid = tabManager.windowUUID
        AppEventQueue.started(.browserUpdatedForAppActivation(uuid))
        defer { AppEventQueue.completed(.browserUpdatedForAppActivation(uuid)) }

        let allWindowUUIDs = (AppContainer.shared.resolve() as WindowManager).windows.keys.map { $0.uuidString.prefix(4) }
        logger.log("BrowserDidBecomeActive. UUID = \(uuid.uuidString.prefix(4)). All windows: \(allWindowUUIDs)",
                   level: .info,
                   category: .lifecycle)

        NightModeHelper.cleanNightModeDefaults()
        dispatchStartAtHomeAction(windowUUID: uuid)
        showVPNStatusPillIfNeeded()
    }

    // MARK: - Summarize
    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        guard motion == .motionShake, summarizerNimbusUtils.isShakeGestureEnabled else { return }
        store.dispatch(
            GeneralBrowserAction(
                windowUUID: windowUUID,
                actionType: GeneralBrowserActionType.shakeMotionEnded
            )
        )
    }

    // MARK: - Start At Home
    private func dispatchStartAtHomeAction(windowUUID: WindowUUID) {
        let startAtHomeAction = StartAtHomeAction(
            windowUUID: windowUUID,
            actionType: StartAtHomeActionType.didBrowserBecomeActive
        )
        store.dispatch(startAtHomeAction)
    }

    private func dismissModalsIfStartAtHome() {
        guard browserViewControllerLens?.browserViewControllerState.shouldStartAtHome ?? false,
              presentedViewController != nil else {
            return
        }

        dismissVC()
    }

    // MARK: - Redux

    func subscribeToRedux() {
        let action = ComponentAction(windowUUID: windowUUID,
                                     actionType: ComponentActionType.addComponent,
                                     component: .browserViewController)
        store.dispatch(action)

        let browserAction = GeneralBrowserMiddlewareAction(
            toolbarPosition: searchBarPosition,
            windowUUID: windowUUID,
            actionType: GeneralBrowserMiddlewareActionType.browserDidLoad)
        store.dispatch(browserAction)

        let uuid = self.windowUUID
        store.subscribe(self, transform: {
            $0.select({ appState in
                return BrowserViewControllerLens(appState: appState, uuid: uuid)
            })
        })
    }

    func unsubscribeFromRedux() {
        let action = ComponentAction(windowUUID: windowUUID,
                                     actionType: ComponentActionType.removeComponent,
                                     component: .browserViewController)
        store.dispatch(action)
        // Note: actual `store.unsubscribe()` is not strictly needed; Redux uses weak subscribers
    }

    func newState(state: BrowserViewControllerLens) {
        let previousLens = browserViewControllerLens
        browserViewControllerLens = state

        if let previousLens, previousLens.isAddressBarMinimized != state.isAddressBarMinimized {
            updateBlurViews()
        }

        if state.browserViewControllerState.reloadWebView {
            updateContentInHomePanel(state.browserViewControllerState.browserViewType)
        }

        if let toast = state.browserViewControllerState.toast {
            self.showToastType(toast: toast)
        }

        if state.browserViewControllerState.showOverlay == true {
            overlayManager.openNewTab(url: nil, newTabSettings: newTabSettings)
        } else if state.browserViewControllerState.showOverlay == false {
            overlayManager.cancelEditing(shouldCancelLoading: false)
        }

        executeNavigationAndDisplayActions()

        handleMicrosurvey(state: state.browserViewControllerState)
        if featureFlagsProvider.isEnabled(.translationLanguagePicker) {
            handleAutoTranslatePrompt(state: state.browserViewControllerState)
        }

        if let selectedTab = tabManager.selectedTab,
           selectedTab.getContentScript(name: ReaderMode.name()) is ReaderMode {
            if isShowingReaderMode(tab: selectedTab) && !contentContainer.hasHomepage {
                showReaderModeBar(animated: false)
            } else {
                hideReaderModeBar(animated: false)
            }
        }

        dismissModalsIfStartAtHome()

        // Center Search: If translating the homepage's embedded proxy bar, start/stop making space for the real address bar
        switch state.homepageSearchBarState.startTranslationAnimation {
        case .startEditing:
            makeRoomForAddressToolbar()

        case .stopEditing:
            removeRoomForAddressToolbar()

        case nil:
            break
        }

        // Center Search: Start part two of the animation to move the Center Search proxy bar up to swap with the real
        // address bar at the top of the screen. This animation has a symmetric animation in HomepageViewController.
        switch state.homepageSearchBarState.startSwapAnimation {
        case .startEditing:
            animateAddressToolbarIn { [weak self] in
                guard let self else { return }

                store.dispatch(
                    HomepageModernAction.didFinishAnimatingCenterSearchBarSwap(direction: .startEditing),
                    forWindowUUID: self.windowUUID
                )
            }

        case .stopEditing:
            animateAddressToolbarOut { [weak self] in
                guard let self else { return }
                store.dispatch(
                    HomepageModernAction.didFinishAnimatingCenterSearchBarSwap(direction: .stopEditing),
                    forWindowUUID: windowUUID
                )
            }
        case nil:
            break
        }

        /// Center Search: Update address bar visibility **after** imperative center search animation blocks have started.
        updateAddressBarVisibility(givenViewSize: self.view.bounds.size)
    }

    /// Shows and hides the address bar. This is necessary for coordinating with the Center Search bar proxy embedded within
    /// the homepage.
    /// - Parameter viewSize: The size of the BVC view. This might be the new size of the view (if animating a rotation).
    ///                       Otherwise, it is simply the BVC view's current `bounds.size`.
    ///
    /// Note: Because we are managing the webpage/homepage swap code imperatively rather than inside of Redux, it is
    /// necessary to call this method on all imperative paths that update the content container's embedded content inside the
    /// BVC. For the same reason, we call this on rotations (since the Center Search is only embedded in portrait).
    private func updateAddressBarVisibility(givenViewSize viewSize: CGSize) {
        guard let lens = browserViewControllerLens else { return }

        // Ideally this computation would live in the Lens, but because of:
        //  A) imperative device rotations (i.e. no Redux events signalling orientation changes)
        //  B) imperative navigations changing BVC's contentContainer (i.e. Redux isn't updated on all nav paths)
        // we have to make a compromise here for an app that's not fully on Redux.
        let areCenterSearchFeatureRequirementsMet = CenterSearchVisibilityHelper.areFeatureRequirementsMet(
            isCenterSearchEnabled: lens.homepageSearchBarState.isCenterSearchEnabled,
            isHomepage: contentContainer.hasHomepage,
            isAddressBarTop: lens.isAddressBarTop,
            frameSize: viewSize
        )

        // If the requirements of the Center Search feature are not met, we must always show the real address bar.
        guard areCenterSearchFeatureRequirementsMet else {
            addressToolbarContainer.alpha = 1.0
            addressToolbarContainer.isHidden = false
            addressToolbarContainer.accessibilityElementsHidden = false
            return
        }

        let shouldShowRealAddressBar = CenterSearchVisibilityHelper.shouldShowRealAddressBar(
            areFeatureRequirementsMet: areCenterSearchFeatureRequirementsMet,
            isAddressBarEditing: lens.isEditingAddressBar,
            isAnimatingCenterSearch: lens.homepageSearchBarState.isAnimating
        )

        addressToolbarContainer.isHidden = !shouldShowRealAddressBar
        addressToolbarContainer.accessibilityElementsHidden = !shouldShowRealAddressBar
    }

    private func makeRoomForAddressToolbar(completion: (() -> Void)? = nil) {
        guard !UIAccessibility.isReduceMotionEnabled else {
            self.view.layoutIfNeeded()
            completion?()
            return
        }

        // Prerequisites for start of two-part animation to reveal the real address bar
        addressToolbarContainer.alpha = 0
        addressToolbarContainer.isHidden = false

        UIView.animate(
            withDuration: HomepageUX.centerSearchBarTapAnimationDuration,
            delay: 0,
            usingSpringWithDamping: HomepageUX.centerSearchBarSpringDamping,
            initialSpringVelocity: 0,
            animations: {
                self.view.layoutIfNeeded()
            }, completion: { _ in
                completion?()
            }
        )
    }

    private func removeRoomForAddressToolbar(completion: (() -> Void)? = nil) {
        guard !UIAccessibility.isReduceMotionEnabled else {
            self.view.layoutIfNeeded()
            completion?()
            return
        }

        // Prerequisites for end of two-part animation to reveal the real address bar
        addressToolbarContainer.alpha = 0
        addressToolbarContainer.isHidden = true

        UIView.animate(
            withDuration: HomepageUX.centerSearchBarTapAnimationDuration,
            delay: 0,
            usingSpringWithDamping: HomepageUX.centerSearchBarSpringDamping,
            initialSpringVelocity: 0,
            animations: {
                self.view.layoutIfNeeded()
            }, completion: { _ in
                completion?()
            }
        )
    }

    private func animateAddressToolbarIn(completion: (() -> Void)? = nil) {
        guard !UIAccessibility.isReduceMotionEnabled else {
            addressToolbarContainer.alpha = 1
            completion?()
            return
        }

        UIView.animate(
            withDuration: HomepageUX.centerSearchBarSwapDuration,
            delay: 0,
            usingSpringWithDamping: HomepageUX.centerSearchBarSpringDamping,
            initialSpringVelocity: 0,
            animations: {
                self.addressToolbarContainer.alpha = 1
            },
            completion: { _ in
                completion?()
            }
        )
    }

    private func animateAddressToolbarOut(completion: (() -> Void)? = nil) {
        guard !UIAccessibility.isReduceMotionEnabled else {
            self.addressToolbarContainer.alpha = 0
            completion?()
            return
        }

        UIView.animate(
            withDuration: HomepageUX.centerSearchBarTapAnimationDuration,
            delay: 0,
            usingSpringWithDamping: HomepageUX.centerSearchBarSpringDamping,
            initialSpringVelocity: 0,
            animations: {
                self.addressToolbarContainer.alpha = 0 // FIXME: Testing, should be 0

                self.view.layoutIfNeeded()
            },
            completion: { _ in
                completion?()
            }
        )
    }

    private func showToastType(toast: ToastType) {
        // This toast is generated from GeneralBrowserActionType.showToast
        switch toast {
        case .clearCookies,
                .shakeToSummarizeNotAvailable,
                .vpnClosedTabs:
            showPlainToast(message: toast.title)
        case .addBookmark(let urlString):
            showBookmarkToast(urlString: urlString, action: .add)
        default:
            let viewModel = ButtonToastViewModel(
                labelText: toast.title,
                buttonText: toast.buttonText)
            let uuid = windowUUID
            let toast = ButtonToast(viewModel: viewModel,
                                    theme: currentTheme(),
                                    completion: { buttonPressed in
                if let action = toast.reduxAction(for: uuid), buttonPressed {
                    store.dispatch(action)
                }
            })

            show(toast: toast)
        }
    }

    private func handleMicrosurvey(state: BrowserViewControllerState) {
        if !state.microsurveyState.showPrompt {
            guard microsurvey != nil else { return }
            removeMicrosurveyPrompt()
        } else if state.microsurveyState.showSurvey {
            guard let model = state.microsurveyState.model else {
                logger.log("Microsurvey model should not be nil", level: .warning, category: .redux)
                return
            }
            navigationHandler?.showMicrosurvey(model: model)
        } else if state.microsurveyState.showPrompt {
            guard microsurvey == nil else { return }
            createMicrosurveyPrompt(with: state.microsurveyState)
        }
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) { (self: Self, _) in
                self.updateVerticalBarBackground()
            }
        }
        #endif

        setupQuickAnswersReturnPill()
        setupEssentialUI()
        subscribeToRedux()
        restoreTabsAfterVPNReconnect()
        updateAddressToolbarContainerPosition(for: traitCollection)
        if isTabScrollRefactoringEnabled {
            setupToolbarAnimator()
        }

        // FXIOS-13551 - testWillNavigateAway calls into viewDidLoad during unit tests, creates a leak
        guard !AppConstants.isRunningUnitTest else { return }
        Task(priority: .background) { [weak self] in
            // App startup telemetry accesses RustLogins to queryLogins, shouldn't be on the app startup critical path
            await self?.trackStartupTelemetry()
        }
    }

    /// While the VPN reconnects at launch, tabs wait so they load through the proxy.
    /// An overlay blocks browsing until then.
    private func restoreTabsAfterVPNReconnect() {
        guard AppEventQueue.activityIsInProgress(.vpnReconnect) else {
            tabManager.restoreTabs()
            return
        }
        let overlay = showVPNReconnectOverlay()
        AppEventQueue.wait(for: .vpnReconnect) { [weak self] in
            ensureMainThread {
                overlay.removeFromSuperview()
                self?.tabManager.restoreTabs()
            }
        }
    }

    private func showVPNReconnectOverlay() -> VPNReconnectOverlayView {
        let overlay: VPNReconnectOverlayView = .build()
        overlay.applyTheme(theme: currentTheme())
        view.addSubview(overlay)
        overlay.pinToSuperview()
        return overlay
    }

    private func setupEssentialUI() {
        addSubviews()
        setupConstraints()
        setupNotifications()
        setupNavigationAppearance()

        overlayManager.setURLBar(urlBarView: addressToolbarContainer)

        if toolbarHelper.shouldShowTabStrip(for: traitCollection) {
            setupTopTabsViewController()
        }

        // Update theme of already existing views
        let theme = currentTheme()
        contentContainer.backgroundColor = theme.colors.layer1
        header.applyTheme(theme: theme)
        overKeyboardContainer.applyTheme(theme: theme)
        bottomContainer.applyTheme(theme: theme)
        bottomContentStackView.applyTheme(theme: theme)
        statusBarOverlay.scrollDelegate = self
        statusBarOverlay.hasTopTabs = toolbarHelper.shouldShowTabStrip(for: traitCollection)
        statusBarOverlay.applyTheme(theme: theme)
        topTabsViewController?.applyTheme()
        webPagePreview.applyTheme(theme: theme)

        KeyboardHelper.defaultHelper.addDelegate(self)
        listenForThemeChanges(withNotificationCenter: notificationCenter)
        applyTheme()
        setupAccessibleActions()

        if #available(iOS 16.0, *) {
            let clipboardHandler = DefaultClipboardBarDisplayHandler(prefs: profile.prefs,
                                                                     windowUUID: windowUUID)
            clipboardHandler.delegate = self
            self.clipboardBarDisplayHandler = clipboardHandler
        } else {
            let clipboardHandler = LegacyClipboardBarDisplayHandler(prefs: profile.prefs,
                                                                    tabManager: tabManager)
            clipboardHandler.delegate = self
            self.clipboardBarDisplayHandler = clipboardHandler
        }

        navigationToolbarContainer.toolbarDelegate = self
        if let scrollController = scrollController as? LegacyTabScrollProvider {
            scrollController.configureToolbarViews(overKeyboardContainer: overKeyboardContainer,
                                                   bottomContainer: bottomContainer,
                                                   headerContainer: header)
        }
        let tapHandler = scrollController.createToolbarTapHandler()
        addressToolbarContainer.onContainerTap = tapHandler

        // Setup UIDropInteraction to handle dragging and dropping
        // links into the view from other apps.
        let dropInteraction = UIDropInteraction(delegate: self)
        view.addInteraction(dropInteraction)
    }

    private func setupTopTabsViewController() {
        let topTabsViewController = TopTabsViewController(tabManager: tabManager, profile: profile)
        topTabsViewController.delegate = self
        addChild(topTabsViewController)
        if traitCollection.duoExpanded,
           // Address bar at the top, tab strip below.
           let addressIndex = header.arrangedSubviews.firstIndex(of: addressToolbarContainer) {
            header.insertArrangedView(topTabsViewController.view, position: addressIndex + 1, animated: false)
        } else {
            // Tab strip at the top, address bar below.
            header.insertArrangedSubview(topTabsViewController.view, at: 0)
        }
        topTabsViewController.didMove(toParent: self)
        self.topTabsViewController = topTabsViewController
    }

    private func setupAccessibleActions() {
        // UIAccessibilityCustomAction subclass holding an AccessibleAction instance does not work,
        // thus unable to generate AccessibleActions and UIAccessibilityCustomActions "on-demand" and need
        // to make them "persistent" e.g. by being stored in BVC
        pasteGoAction = AccessibleAction(name: .PasteAndGoTitle, handler: { [weak self] () -> Bool in
            guard let self, let pasteboardContents = UIPasteboard.general.string else { return false }
            openBrowser(searchTerm: pasteboardContents)
            searchController?.searchTelemetry?.interactionType = .pasted
            return true
        })
        pasteAction = AccessibleAction(name: .PasteTitle, handler: {  [weak self] () -> Bool in
            guard let self, let pasteboardContents = UIPasteboard.general.string else { return false }
            // Enter overlay mode and make the search controller appear.
            overlayManager.openSearch(with: pasteboardContents)
            searchController?.searchTelemetry?.interactionType = .pasted
            return true
        })
        copyAddressAction = AccessibleAction(name: .CopyAddressTitle, handler: { [weak self] () -> Bool in
            guard let self else { return false }
            let fallbackURL = tabManager.selectedTab?.currentURL()
            if let url = tabManager.selectedTab?.canonicalURL?.displayURL ?? fallbackURL {
                UIPasteboard.general.url = url
            }
            return true
        })
    }

    private func setupNavigationAppearance() {
        // TODO: FXIOS-13342 - replace this string with .FirefoxHomepage.ScreenTitle once it is translated (v144)
        title = .SettingsHomePageSectionName
        navigationItem.backButtonDisplayMode = .generic
    }

    // MARK: - Notifiable

    nonisolated private func shouldHandleNotificationSynchronously(_ notification: Notification.Name) -> Bool {
        // Whether to respond to the notification synchronously. Main thread notifications will (by default)
        // be handled in a Task which allows the concurrency engine to schedule the work asynchronously.
        // If a notification returns `true` here, then it will instead be wrapped in an `ensureMainThread`
        // which (if the notification arrives on the MT) will perform the notification handler immediately.
        switch notification {
        case UIApplication.willResignActiveNotification:
            // Handle immediately since this is where we display the PBM privacy screen
            return true
        default:
            return false
        }
    }

    func handleNotifications(_ notification: Notification) {
        let notificationName = notification.name
        let windowScene = notification.object as? UIWindowScene
        let announcementText = notification.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String
        let dictionary = notification.object as? NSDictionary
        let searchBarPosition = dictionary?[PrefsKeys.FeatureFlags.SearchBarPosition] as? SearchBarPosition
        let windowUUID = notification.windowUUID
        let zoomSetting = notification.userInfo?["zoom"] as? DomainZoomLevel

        if shouldHandleNotificationSynchronously(notificationName) {
            ensureMainThread {
                self.performNotificationHandler(notificationName,
                                                windowScene: windowScene,
                                                announcementText: announcementText,
                                                zoomSetting: zoomSetting,
                                                windowUUID: windowUUID,
                                                searchBarPosition: searchBarPosition)
            }
        } else {
            // TODO: [FXIOS-16160] We should migrate all of our handlers to ensureMainThread.
            Task { @MainActor [weak self] in
                guard let self else { return }
                performNotificationHandler(notificationName,
                                           windowScene: windowScene,
                                           announcementText: announcementText,
                                           zoomSetting: zoomSetting,
                                           windowUUID: windowUUID,
                                           searchBarPosition: searchBarPosition)
            }
        }
    }

    @MainActor
    private func performNotificationHandler(_ notificationName: Notification.Name,
                                            windowScene: UIWindowScene?,
                                            announcementText: String?,
                                            zoomSetting: DomainZoomLevel?,
                                            windowUUID: WindowUUID?,
                                            searchBarPosition: SearchBarPosition?) {
        // swiftlint:disable:next closure_body_length
        switch notificationName {
        case UIApplication.willTerminateNotification:
            applicationWillTerminate()
        case UIApplication.willResignActiveNotification:
            appWillResignActiveNotification()
        case UIApplication.didBecomeActiveNotification:
            appDidBecomeActiveNotification()
        case UIApplication.didEnterBackgroundNotification:
            appDidEnterBackgroundNotification()
        case UIScene.didEnterBackgroundNotification:
            sceneDidEnterBackgroundNotification(windowScene: windowScene)
        case UIScene.didActivateNotification:
            sceneDidActivateNotification()
        case UIAccessibility.announcementDidFinishNotification:
            didFinishAnnouncement(announcementText: announcementText)
        case UIAccessibility.reduceTransparencyStatusDidChangeNotification:
            onReduceTransparencyStatusDidChange()
        case .FirefoxAccountStateChange:
            appMenuBadgeUpdate()
        case .SearchBarPositionDidChange:
            searchBarPositionDidChange(newSearchBarPosition: searchBarPosition)
        case .DidTapUndoCloseAllTabToast:
            didTapUndoCloseAllTabToast(notificationWindowUUID: windowUUID)
        case .PendingBlobDownloadAddedToQueue:
            didAddPendingBlobDownloadToQueue()
        case .SearchSettingsDidUpdateDefaultSearchEngine:
            updateForDefaultSearchEngineDidChange()
        case .PageZoomLevelUpdated:
            handlePageZoomLevelUpdated(notificationWindowUUID: windowUUID, zoomSetting: zoomSetting)
        case .PageZoomSettingsChanged:
            handlePageZoomSettingsChanged()
        case .RemoteTabNotificationTapped:
            openRecentlyClosedTabs()
        case .StopDownloads:
            onStopDownloads(notificationWindowUUID: windowUUID)
        case .SettingsDismissed:
            onSettingsDismissed()
        case .ReadingListUpdated:
            updateReaderModeBar()
        default: break
        }
    }

    private func setupNotifications() {
        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [
                UIApplication.willResignActiveNotification,
                UIApplication.didBecomeActiveNotification,
                UIApplication.didEnterBackgroundNotification,
                UIApplication.willTerminateNotification,
                UIScene.didEnterBackgroundNotification,
                UIScene.didActivateNotification,
                UIAccessibility.announcementDidFinishNotification,
                UIAccessibility.reduceTransparencyStatusDidChangeNotification,
                .FirefoxAccountStateChange,
                .SearchBarPositionDidChange,
                .DidTapUndoCloseAllTabToast,
                .PendingBlobDownloadAddedToQueue,
                .SearchSettingsDidUpdateDefaultSearchEngine,
                .PageZoomLevelUpdated,
                .PageZoomSettingsChanged,
                .RemoteTabNotificationTapped,
                .StopDownloads,
                .SettingsDismissed,
                .ReadingListUpdated
            ]
        )
    }

    private func onSettingsDismissed() {
        // FXIOS-13959: Changing address toolbar position from settings prevents content interaction homepage/webpage
        // This bug is only happening in iOS 15 + 16
        // Trigger a layout refresh to correctly position mask for translucent toolbars
        // Remove when support for iOS 15 + 16 is dropped: FXIOS-14024
        if #unavailable(iOS 17) {
            view.setNeedsLayout()
            view.layoutIfNeeded()
        }
    }

    private func onStopDownloads(notificationWindowUUID: WindowUUID?) {
        guard let notificationWindowUUID,
              notificationWindowUUID == windowUUID else { return }
        downloadToast?.dismiss(true)
        stopDownload(buttonPressed: true)
    }

    private func onReduceTransparencyStatusDidChange() {
        updateBlurViews()
        addOrUpdateMaskViewIfNeeded()

        store.dispatch(ToolbarModernAction.translucencyDidChange(isTranslucent: toolbarHelper.shouldBlur()),
                       forWindowUUID: windowUUID)
    }

    private func addAddressToolbar() {
        addressToolbarContainer.configure(
            windowUUID: windowUUID,
            profile: profile,
            searchEnginesManager: searchEnginesManager,
            delegate: self,
            isUnifiedSearchEnabled: isUnifiedSearchEnabled,
            isBottomSearchBar: isBottomSearchBar
        )
        addressToolbarContainer.applyTheme(theme: currentTheme())
        addressToolbarContainer.addToParent(parent: isBottomSearchBar ? overKeyboardContainer : header)

        guard isSwipingTabsEnabled else { return }
        tabSwipeGestureHandler = TabSwipeGestureHandler(
            addressToolbarContainer: addressToolbarContainer,
            contentContainer: contentContainer,
            webPagePreview: webPagePreview,
            statusBarOverlay: statusBarOverlay,
            tabManager: tabManager,
            windowUUID: windowUUID,
            screenshotHelper: screenshotHelper,
            prefs: profile.prefs,
            swipeGestureFeatureFlagProvider: swipeGestureFeatureFlagProvider
        )
        tabSwipeGestureHandler?.delegate = self
    }

    func addSubviews() {
        if swipeGestureFeatureFlagProvider.isInteractiveGestureEnabled {
            view.addSubview(swipeUpTabWebViewPreview)
        }
        if isSwipingTabsEnabled {
            view.addSubviews(webPagePreview)
        }
        view.addSubviews(contentContainer)

        view.addSubview(topTouchArea)

        // Work around for covering the non-clipped web view content
        view.addSubview(statusBarOverlay)

        // Setup the URL bar, wrapped in a view to get transparency effect
        addAddressToolbar()

        view.addSubview(header)
        view.addSubview(bottomContentStackView)

        bottomContainer.addArrangedSubview(navigationToolbarContainer)
        view.addSubview(bottomContainer)

        // add overKeyboardContainer after bottomContainer so the address toolbar shadow
        // for bottom toolbar doesn't get clipped
        view.addSubview(overKeyboardContainer)

        if isSwipingTabsEnabled {
            tabSwipeGestureHandler?.newTabSettingsProvider = { [weak self] in
                return self?.newTabSettings
            }
        }
        if swipeGestureFeatureFlagProvider.isAnyGestureEnabled {
            swipeUpTabWebViewPreviewGestureHandler.setupGesture(on: addressToolbarContainer)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)

        updateTabCountUsingTabManager(tabManager, animated: false)
        updateToolbarStateForTraitCollection(traitCollection, shouldUpdateBlurViews: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        if let toast = self.pendingToast {
            self.pendingToast = nil
            show(toast: toast, afterWaiting: ButtonToast.UX.delay)
        }

        browserDelegate?.browserHasLoaded()
        AppEventQueue.signal(event: .browserIsReady)

        logCurrentNimbusExperimentsState()
    }

    /// Logging current Nimbus state
    private func logCurrentNimbusExperimentsState() {
        let currentExperiments = Experiments.shared.getAvailableExperiments()
            .map { mirrorToString($0) }
            .joined(separator: ", ")

        logger.log(
            "Current Nimbus available experiments configuration: \(currentExperiments)",
            level: .info,
            category: .experiments
        )
    }

    private func mirrorToString(_ object: Any) -> String {
        let mirror = Mirror(reflecting: object)
        var parts: [String] = []

        for child in mirror.children {
            if let label = child.label {
                parts.append("\(label): \(child.value)")
            } else {
                parts.append(String(describing: child.value))
            }
        }

        return "[\(parts.joined(separator: ", "))]"
    }

    func willNavigateAway(from tab: Tab?) {
        guard let tab else { return }

        let screenshotHelper = self.screenshotHelper
        let windowUUID = self.windowUUID
        let screenshotBounds = CGRect(
            x: self.contentContainer.frame.origin.x,
            y: -self.contentContainer.frame.origin.y,
            width: self.view.frame.width,
            height: self.view.frame.height
        )

        let takeScreenshot = {
            screenshotHelper.takeScreenshot(
                tab,
                windowUUID: windowUUID,
                screenshotBounds: screenshotBounds
            )
        }

        // Take screenshot asynchronously to avoid blocking navigation
        DispatchQueue.main.async {
            takeScreenshot()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let systemTopBarLayoutGuide = browserLayoutManager.updateHeaderBarLayout(
            isBottomSearchBar: isBottomSearchBar,
            addressToolbar: addressToolbarContainer
        )
        addressToolbarContainer.updateSystemTopBarLayoutGuide(systemTopBarLayoutGuide, isBottomSearchBar: isBottomSearchBar)
        addressToolbarContainer.progressBarAnchorView = tabStripBelowAddressBar
        header.scrollCollapsibleView = tabStripBelowAddressBar

        // Documentation found in https://mozilla-hub.atlassian.net/browse/FXIOS-10952
        checkForJSAlerts()
        adjustURLBarHeightBasedOnLocationViewHeight()

        // when toolbars are hidden/shown the mask on the content view that is used for
        // toolbar translucency needs to be updated
        // This also required for iPad rotation
        addOrUpdateMaskViewIfNeeded()
        updateContentContainerTopConstraint()
        updateQuickAnswersReturnPillLayout(animated: false)

        // Update available height for the homepage
        dispatchAvailableContentHeightChangedAction()
    }

    func checkForJSAlerts() {
        guard tabManager.selectedTab?.hasJavascriptAlertPrompt() ?? false else { return }

        if presentedViewController == nil {
            // We can show the alert, let's show it
            guard let nextAlert = tabManager.selectedTab?.dequeueJavascriptAlertPrompt() else { return }
            let alertController = nextAlert.alertController()
            alertController.delegate = self
            present(alertController, animated: true)
        } else {
            // We cannot show the alert right now but there is one queued on the selected tab
            // check after a delay if we can show it
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.checkForJSAlerts()
            }
        }
    }

    private func adjustURLBarHeightBasedOnLocationViewHeight() {
        // Adjustment for landscape on the urlbar
        // need to account for inset and remove it when keyboard is showing
        let showNavToolbar = toolbarHelper.shouldShowNavigationToolbar(for: traitCollection)
        let isKeyboardShowing = keyboardState != nil

        if !showNavToolbar && isBottomSearchBar && !isKeyboardShowing {
            overKeyboardContainer.addBottomInsetSpacer(spacerHeight: UIConstants.BottomInset)
            overKeyboardContainer.moveSpacerToBack()

            // make sure the bottom inset spacer has the right color/translucency
            overKeyboardContainer.applyTheme(theme: themeManager.getCurrentTheme(for: windowUUID))
        } else {
            overKeyboardContainer.removeBottomInsetSpacer()
        }
    }

    override func willTransition(
        to newCollection: UITraitCollection,
        with coordinator: UIViewControllerTransitionCoordinator
    ) {
        super.willTransition(to: newCollection, with: coordinator)

        // During split screen launching on iPad, this callback gets fired before viewDidLoad gets a chance to
        // set things up. Make sure to only update the toolbar state if the view is ready for it.
        if isViewLoaded {
            updateToolbarStateForTraitCollection(newCollection)
        }

        displayedPopoverController?.dismiss(animated: true, completion: nil)
        coordinator.animate(alongsideTransition: { context in
            self.scrollController.showToolbars(animated: false)
        }, completion: nil)
        webPagePreview.invalidateScreenshotData()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)

        let popover = displayedPopoverController
        dismissVisibleMenus()
        let legacyScrollController = scrollController as? LegacyTabScrollProvider

        coordinator.animate(alongsideTransition: { [self] context in
            legacyScrollController?.updateMinimumZoom()
            topTabsViewController?.scrollToCurrentTab(false, centerCell: false)
            searchController?.view.layoutIfNeeded()

            // Center Search: Update visibility on imperative (non-Redux) device rotations
            if CenterSearchVisibilityHelper.isOrientationCompatibleWithCenterSearch(givenSize: size) {
                // If going from iPhone landscape -> portrait, don't animate; immediately hide the address bar because the
                // homepage's Center Search bar will become visible
                UIView.performWithoutAnimation {
                    updateAddressBarVisibility(givenViewSize: size)
                }
            } else {
                // If going from iPhone portrait -> landscape, animate the toolbar change
                updateAddressBarVisibility(givenViewSize: size)
            }
        }, completion: { [weak self] _ in
            legacyScrollController?.traitCollectionDidChange()
            legacyScrollController?.setMinimumZoom()
            self?.setNeedsStatusBarAppearanceUpdate()
            guard let self, let popover else { return }
            self.displayedPopoverController = popover
            self.updateDisplayedPopoverProperties?()
            self.present(popover, animated: false, completion: nil)
        })
        microsurvey?.setNeedsUpdateConstraints()
        webPagePreview.invalidateScreenshotData()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        DispatchQueue.main.async { [self] in
            // Only update position if device size class changed (rotation, split view, etc.)
            // Skip other trait changes like Dark Mode, App Moving to Background State that don't affect layout.
            if traitCollection.verticalSizeClass != previousTraitCollection?.verticalSizeClass ||
                traitCollection.horizontalSizeClass != previousTraitCollection?.horizontalSizeClass {
                #if compiler(>=6.4)
                if #available(iOS 27.1, *) {
                    setNeedsUpdateOfVerticalBarConfiguration()
                }
                #endif
                updateHeaderConstraints()
                updateAddressToolbarContainerPosition(for: traitCollection)
                updateZoomPageBarPlacement()
                updateQuickAnswersReturnPillLayout(animated: false)
            }
            updateToolbarStateForTraitCollection(traitCollection)
        }
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            themeManager.applyThemeUpdatesToWindows()
        }

        // Everything works fine on iPad orientation switch (because CFR remains anchored to the same button),
        // so only necessary to dismiss when vertical size class changes
        if previousTraitCollection?.verticalSizeClass != traitCollection.verticalSizeClass {
            if navigationContextHintVC.isPresenting {
                navigationContextHintVC.dismiss(animated: true)
            }
            // isPresenting is nil when going from landscape to portrait
            // In general we want to dismiss when changing layout on iPhone
            if summarizeToolbarEntryContextHintVC.isPresenting || UIDevice.current.userInterfaceIdiom == .phone {
                summarizeToolbarEntryContextHintVC.dismiss(animated: true)
            }
        }
    }

    // MARK: - Constraints

    private func setupConstraints() {
        NSLayoutConstraint.activate([
            contentContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: overKeyboardContainer.topAnchor),

            topTouchArea.topAnchor.constraint(equalTo: view.topAnchor),
            topTouchArea.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topTouchArea.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            statusBarOverlay.topAnchor.constraint(equalTo: view.topAnchor),
            statusBarOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            statusBarOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            statusBarOverlay.bottomAnchor.constraint(equalTo: header.bottomAnchor),
        ])

        let topTouchAreaHeight = isBottomSearchBar ? 0 : UX.showHeaderTapAreaHeight
        topTouchAreaHeightConstraint = topTouchArea.heightAnchor.constraint(equalToConstant: topTouchAreaHeight)
        topTouchAreaHeightConstraint?.isActive = true

        if isSwipingTabsEnabled {
            NSLayoutConstraint.activate([
                webPagePreview.topAnchor.constraint(equalTo: view.topAnchor),
                webPagePreview.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                webPagePreview.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                webPagePreview.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }

        if swipeGestureFeatureFlagProvider.isInteractiveGestureEnabled {
            swipeUpTabWebViewPreview.pinToSuperview()
        }

        browserLayoutManager.setScrollController(scrollController as? LegacyTabScrollProvider)
        browserLayoutManager.setupHeaderConstraints(isBottomSearchBar: isBottomSearchBar)
        browserLayoutManager.setupBottomContainerConstraints()
        browserLayoutManager.setupBottomContentStackViewConstraints()
        browserLayoutManager.setupOverKeyboardContainerConstraints()
        overKeyboardContainerConstraint = browserLayoutManager.overKeyboardContainerConstraint
        bottomContainerConstraint = browserLayoutManager.bottomContainerConstraint
        setupBlurViews()
        updateContentContainerTopConstraint()
    }

    private func setupBlurViews() {
        view.insertSubview(topBlurView, aboveSubview: contentContainer)
        view.insertSubview(bottomBlurView, aboveSubview: contentContainer)

        view.insertSubview(backgroundView,
                           belowSubview: isSwipingTabsEnabled ? webPagePreview : contentContainer)
        view.insertSubview(verticalBarBackgroundView, aboveSubview: backgroundView)

        NSLayoutConstraint.activate([
            topBlurView.topAnchor.constraint(equalTo: view.topAnchor),
            topBlurView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            topBlurView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            topBlurView.bottomAnchor.constraint(equalTo: header.bottomAnchor),

            bottomBlurView.topAnchor.constraint(equalTo: overKeyboardContainer.topAnchor),
            bottomBlurView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            bottomBlurView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            bottomBlurView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            backgroundView.topAnchor.constraint(equalTo: view.topAnchor),
            backgroundView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            backgroundView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        verticalBarBackgroundView.pinToSuperview()
    }

    func updateContentContainerTopConstraint() {
        guard isHomepagePinnedHeaderEnabled else {
            activateDefaultContentContainerTopConstraint()
            return
        }

        guard isViewLoaded else { return }

        // Rebuild the top constraint and z-order only when the homepage pinning state changes,
        // or when the constraint has not been created yet. When homepage content has a pinned header,
        // we move the content to the front so the pinned section header can sit above the other views.
        // Otherwise, the other views stays in front of the content container.
        if isContentContainerPinnedToScreenTop != shouldPinContentContainerToScreenTop
           || contentContainerTopConstraint == nil {
            isContentContainerPinnedToScreenTop = shouldPinContentContainerToScreenTop
            contentContainerTopConstraint?.isActive = false
            contentContainerTopConstraint = contentContainer.topAnchor.constraint(
                equalTo: shouldPinContentContainerToScreenTop ? view.topAnchor : header.bottomAnchor
            )
            contentContainerTopConstraint?.isActive = true

            let frontViews = shouldPinContentContainerToScreenTop
                ? [contentContainer, bottomBlurView, bottomContentStackView, bottomContainer, overKeyboardContainer]
                : [topBlurView, bottomBlurView, topTouchArea, statusBarOverlay, header,
                   bottomContentStackView, bottomContainer, overKeyboardContainer]
            frontViews.filter { $0.superview === view }.forEach(view.bringSubviewToFront)
            quickAnswersReturnPillPresenter?.bringPillToFront()
            vpnStatusPillPresenter.bringPillToFront()
            if let searchView = searchController?.view, searchView.superview === view {
                view.bringSubviewToFront(searchView)
            }
        }

        guard let homepageViewController = contentContainer.contentController as? HomepageViewController else { return }

        // When the homepage is pinned to the top of the screen, BVC needs to account for
        // the status bar overlay height (safe area insets).
        // Otherwise, the homepage remains pinned to header.bottomAnchor and no extra inset is needed.
        let homepageTopContentInset = shouldPinContentContainerToScreenTop ? statusBarOverlay.frame.height : 0
        homepageViewController.updateTopContentInset(homepageTopContentInset)
    }

    /// Keeps the original content container top constraint in place when homepage pinned header is disabled,
    /// pinning the content container top to the header bottom.
    private func activateDefaultContentContainerTopConstraint() {
        let hasActiveLegacyConstraint = isContentContainerPinnedToScreenTop == false
            && contentContainerTopConstraint?.isActive == true
        guard !hasActiveLegacyConstraint else { return }

        contentContainerTopConstraint?.isActive = false
        contentContainerTopConstraint = contentContainer.topAnchor.constraint(equalTo: header.bottomAnchor)
        isContentContainerPinnedToScreenTop = false

        guard contentContainer.superview != nil,
              header.superview != nil else { return }

        contentContainerTopConstraint?.isActive = true
    }

    private func updateHeaderConstraints() {
        browserLayoutManager.updateHeaderConstraints(isBottomSearchBar: isBottomSearchBar)
    }

    override func updateViewConstraints() {
        topTouchAreaHeightConstraint?.constant = isBottomSearchBar ? 0 : UX.showHeaderTapAreaHeight

        updateOverKeyboardContainerConstraints()
        adjustBottomSearchBarForKeyboard()
        updateBottomContentStackViewConstraints()

        super.updateViewConstraints()
    }

    func updateOverKeyboardContainerConstraints() {
        browserLayoutManager.updateOverKeyboardContainerConstraints(
            isBottomSearchBar: isBottomSearchBar,
            hasZoomPageBar: zoomPageBar?.superview === overKeyboardContainer)
    }

    /// Updates the bottom constraint of `bottomContentStackView` (login snackbar, FindInPageBar).
    /// Must be called whenever the keyboard or toolbar layout changes.
    /// With a bottom search bar, if find in page is on then the keyboard spacer
    /// is skipped so the bottom content pins above the keyboard instead.
    private func updateBottomContentStackViewConstraints() {
        browserLayoutManager.updateBottomContentStackViewConstraints(
            shouldPushAboveKeyboardContainer: shouldPushAboveKeyboardContainer,
            keyboardState: keyboardState)
    }

    private func adjustBottomSearchBarForKeyboard() {
        let keyboardHeight = keyboardState?.intersectionHeightForView(view) ?? 0
        let isKeyboardVisible = keyboardHeight > 0

        guard shouldPushAboveKeyboardContainer, isKeyboardVisible else {
            overKeyboardContainer.removeKeyboardSpacer()
            return
        }

        // Temporary sitecompat workaround for FXIOS-15487. See comments in `bug15487_isGoogleAIPage()`.
        let toolbarState = store.state.componentState(ToolbarState.self, for: .toolbar, window: windowUUID)
        let isEditing = toolbarState?.addressToolbar.isEditing == true
        if !isEditing,
           tabManager.selectedTab?.bug15487_isGoogleAIPage() ?? false,
           traitCollection.verticalSizeClass != .compact,
           traitCollection.horizontalSizeClass != .regular {
            overKeyboardContainer.removeKeyboardSpacer()
            return
        }

        // To avoid some UI glitches, when authentication is in progress
        // we don't need to update/change keyboard spacer
        guard !appAuthenticator.isAuthenticating else { return }

        let toolbarHeightOffset = addressToolbarContainer.offsetForKeyboardAccessory(
            hasAccessoryView: tabManager.selectedTab?.webView?.accessoryView != nil
        )
        let spacerHeight = getKeyboardSpacerHeight(keyboardHeight: keyboardHeight - toolbarHeightOffset)
        overKeyboardContainer.addKeyboardSpacer(spacerHeight: spacerHeight)

        // make sure the keyboard spacer has the right color/translucency
        overKeyboardContainer.applyTheme(theme: themeManager.getCurrentTheme(for: windowUUID))
    }

    private func getKeyboardSpacerHeight(keyboardHeight: CGFloat) -> CGFloat {
        let toolBarHeight = navigationToolbarContainer.isHidden ? 0 : UIConstants.BottomToolbarHeight
        return keyboardHeight - toolBarHeight
    }

    fileprivate func showQueuedAlertIfAvailable() {
        if let queuedAlertInfo = tabManager.selectedTab?.dequeueJavascriptAlertPrompt() {
            let alertController = queuedAlertInfo.alertController()
            alertController.delegate = self
            present(alertController, animated: true, completion: nil)
        }
    }

    func resetBrowserChrome() {
        [header, overKeyboardContainer].forEach { view in
            view?.transform = .identity
        }
    }

    // MARK: - Manage embedded content

    func frontEmbeddedContent(_ viewController: ContentContainable) {
        contentContainer.update(content: viewController)
        updateAddressBarVisibility(givenViewSize: self.view.bounds.size)
        updateVerticalBarBackground()
        statusBarOverlay.resetState(isHomepage: contentContainer.hasHomepage)
        updateContentContainerTopConstraint()

        // Documentation found in https://mozilla-hub.atlassian.net/browse/FXIOS-10952
        // FXIOS-11036 - Investigate improvement to JavaScript alert dequeueing
        checkForJSAlerts()
    }

    /// Embed a ContentContainable inside the content container
    /// - Parameter viewController: the view controller to embed inside the content container
    /// - Returns: True when the content was successfully embedded
    func embedContent(_ viewController: ContentContainable) -> Bool {
        guard contentContainer.canAdd(content: viewController) else { return false }

        addChild(viewController)
        viewController.willMove(toParent: self)
        contentContainer.add(content: viewController)
        updateAddressBarVisibility(givenViewSize: self.view.bounds.size)

        // Forces a layout pass for the homepage to fix a Duo bug where a stale layout
        // animates when the homepage is selected after folding/unfolding the device
        if viewController is HomepageViewController {
            contentContainer.layoutIfNeeded()
        }
        viewController.didMove(toParent: self)
        updateVerticalBarBackground()
        statusBarOverlay.resetState(isHomepage: contentContainer.hasHomepage)
        updateContentContainerTopConstraint()

        // To make sure the content views content is extending under the toolbars we disable clip to bounds
        // for the first two layers of views other than a web view
        if toolbarHelper.shouldBlur() && !viewController.isKind(of: WebviewViewController.self) {
            // Only update clipsToBounds if the first view layer has it turned on currently
            if viewController.view.clipsToBounds {
                viewController.view.clipsToBounds = false
                viewController.view.subviews.forEach { $0.clipsToBounds = false }
            }
        }

        UIAccessibility.post(notification: UIAccessibility.Notification.screenChanged, argument: nil)
        return true
    }

    /// Show the home page embedded in the contentContainer
    /// - Parameter inline: Inline is true when the homepage is created from the tab tray, a long press
    /// on the tab bar to open a new tab or by pressing the home page button on the tab bar. Inline is false when
    /// it's the zero search page, aka when the home page is shown by clicking the url bar from a loaded web page.
    func showEmbeddedHomepage(inline: Bool, isPrivate: Bool) {
        resetCFRsTimer()

        if isPrivate {
            browserDelegate?.showPrivateHomepage(overlayManager: overlayManager)
            return
        }

        browserDelegate?.showHomepage(
            overlayManager: overlayManager,
            isZeroSearch: inline,
            statusBarScrollDelegate: statusBarOverlay,
            toastContainer: contentContainer
        )
    }

    func showEmbeddedWebview() {
        guard let selectedTab = tabManager.selectedTab,
              let webView = selectedTab.webView else {
            logger.log("Webview of selected tab was not available", level: .debug, category: .lifecycle)
            return
        }

        browserDelegate?.show(webView: webView)
    }

    // MARK: - Document Loading

    func showDocumentLoadingView() {
        guard documentLoadingView == nil else { return }
        let documentLoadingView = TemporaryDocumentLoadingView()
        documentLoadingView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(documentLoadingView)
        NSLayoutConstraint.activate([
            documentLoadingView.topAnchor.constraint(equalTo: header.bottomAnchor),
            documentLoadingView.bottomAnchor.constraint(equalTo: overKeyboardContainer.topAnchor),
            documentLoadingView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            documentLoadingView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
        ])

        view.bringSubviewToFront(header)
        view.bringSubviewToFront(overKeyboardContainer)
        quickAnswersReturnPillPresenter?.bringPillToFront()
        vpnStatusPillPresenter.bringPillToFront()
        documentLoadingView.animateLoadingAppearanceIfNeeded()
        documentLoadingView.applyTheme(theme: currentTheme())
        self.documentLoadingView = documentLoadingView
    }

    func removeDocumentLoadingView() {
        guard let documentLoadingView else { return }
        UIView.animate(withDuration: 0.3) {
            documentLoadingView.alpha = 0.0
        } completion: { _ in
            documentLoadingView.removeFromSuperview()
            self.documentLoadingView = nil
        }
    }

    // MARK: - Quick Answers return pill

    private func setupQuickAnswersReturnPill() {
        guard featureFlagsProvider.isEnabled(.quickAnswers),
              featureFlagsProvider.isEnabled(.quickAnswersReturnToAnswer) else { return }
        quickAnswersReturnPillPresenter = QuickAnswersReturnPillPresenter(
            hostView: view,
            anchorView: bottomContentStackView,
            overlayState: overlayManager
        )
    }

    /// Does nothing when Quick Answers or return to answer is disabled.
    func showQuickAnswersReturnPill(
        question: String,
        onTap: @escaping (Bool) -> Void,
        onSwipeAway: @escaping () -> Void
    ) {
        guard let quickAnswersReturnPillPresenter else { return }
        scrollController.showToolbars(animated: false)
        quickAnswersReturnPillPresenter.show(
            question: question,
            theme: currentTheme(),
            onTap: onTap,
            onSwipeAway: onSwipeAway
        )
        updateQuickAnswersReturnPillLayout(animated: false)
    }

    func hideQuickAnswersReturnPill() {
        quickAnswersReturnPillPresenter?.hide()
    }

    private func updateQuickAnswersReturnPillLayout(animated: Bool) {
        guard let quickAnswersReturnPillPresenter, quickAnswersReturnPillPresenter.isShowingPill else { return }
        let context = quickAnswersReturnPillLayoutContext
        // Minimizing can change the location capsule's constraints. The legacy scroll controller lays out the
        // whole view while minimizing, but the refactored one only animates transforms, so settle them here.
        if isTabScrollRefactoringEnabled && context.isMinimized && context.isBottomSearchBar {
            addressToolbarContainer.layoutIfNeeded()
        }
        quickAnswersReturnPillPresenter.updateLayout(quickAnswersReturnPillLayoutContext, animated: animated)
    }

    // MARK: - VPN status pill

    // shows the pill when the app returns from background after the inactivity threshold,
    // only if vpn was on at background time
    private func showVPNStatusPillIfNeeded() {
        guard let backgroundDate = vpnStatusPillBackgroundDate,
              VPNStatusPillPresenter.skipNextInactivityThreshold
                || VPNStatusPillPresenter.hasReachedInactivityThreshold(since: backgroundDate),
              featureFlagsProvider.isEnabled(.vpnFeature),
              featureFlagsProvider.isEnabled(.vpnStatusPill)
        else { return }
        vpnStatusPillBackgroundDate = nil
        VPNStatusPillPresenter.skipNextInactivityThreshold = false // for debug setting
        vpnStatusPillPresenter.show(theme: currentTheme())
    }

    // MARK: - Microsurvey
    private func setupMicrosurvey() {
        guard featureFlagsProvider.isEnabled(.microsurvey), microsurvey == nil else { return }

        store.dispatch(
            MicrosurveyPromptAction(windowUUID: windowUUID, actionType: MicrosurveyPromptActionType.showPrompt)
        )
    }

    private func updateMicrosurveyConstraints() {
        guard let microsurvey else { return }

        microsurvey.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(microsurvey)

        // We opted out from using bottomContentStackView, because the microsurvey
        // should be associated with the view underneath as if one view.
        // Hence, no border should exist between microsurvey and below view.
        if isBottomSearchBar {
            overKeyboardContainer.addArrangedViewToTop(microsurvey, animated: false, completion: {
                self.view.layoutIfNeeded()
            })
        } else {
            bottomContainer.addArrangedViewToTop(microsurvey, animated: false, completion: {
                self.view.layoutIfNeeded()
            })
        }

        microsurvey.applyTheme(theme: themeManager.getCurrentTheme(for: windowUUID))
    }

    private func createMicrosurveyPrompt(with state: MicrosurveyPromptState) {
        self.microsurvey = MicrosurveyPromptView(
            state: state,
            windowUUID: windowUUID,
            inOverlayMode: overlayManager.inOverlayMode
        )
        updateMicrosurveyConstraints()
    }

    private func removeMicrosurveyPrompt() {
        guard let microsurvey else { return }

        if isBottomSearchBar {
            overKeyboardContainer.removeArrangedView(microsurvey)
        } else {
            bottomContainer.removeArrangedView(microsurvey)
        }

        self.microsurvey = nil
    }

    // MARK: - Auto-Translate Prompt

    private func handleAutoTranslatePrompt(state: BrowserViewControllerState) {
        if state.autoTranslatePromptState.showPrompt {
            showAutoTranslatePrompt()
        } else {
            removeAutoTranslatePrompt()
        }
    }

    private func showAutoTranslatePrompt() {
        guard autoTranslatePrompt == nil else { return }
        let prompt = AutoTranslatePromptView(windowUUID: windowUUID)
        autoTranslatePrompt = prompt

        if isBottomSearchBar {
            overKeyboardContainer.addArrangedViewToTop(prompt, animated: false, completion: nil)
        } else {
            bottomContainer.addArrangedViewToTop(prompt, animated: false, completion: nil)
        }
        overKeyboardContainer.scrollCollapsibleView = isBottomSearchBar ? prompt : nil

        prompt.applyTheme(theme: themeManager.getCurrentTheme(for: windowUUID))
    }

    private func removeAutoTranslatePrompt() {
        guard let prompt = autoTranslatePrompt else { return }
        prompt.removeFromSuperview()
        autoTranslatePrompt = nil
    }

    private func updateAutoTranslatePromptConstraints() {
        guard let prompt = autoTranslatePrompt else { return }
        prompt.removeFromSuperview()

        if isBottomSearchBar {
            overKeyboardContainer.addArrangedViewToTop(prompt, animated: false, completion: nil)
        } else {
            bottomContainer.addArrangedViewToTop(prompt, animated: false, completion: nil)
        }
        overKeyboardContainer.scrollCollapsibleView = isBottomSearchBar ? prompt : nil

        prompt.applyTheme(theme: themeManager.getCurrentTheme(for: windowUUID))
    }

    // MARK: - Native Error Page

    func showEmbeddedNativeErrorPage(_ errorPage: NativeErrorPageURL) {
        browserDelegate?.showNativeErrorPage(errorPage)
    }

    // MARK: - Update content

    func updateContentInHomePanel(_ browserViewType: BrowserViewType) {
        logger.log("Update content on browser view controller with type \(browserViewType)",
                   level: .info,
                   category: .coordinator)

        switch browserViewType {
        case .normalHomepage:
            showEmbeddedHomepage(inline: true, isPrivate: false)
        case .privateHomepage:
            showEmbeddedHomepage(inline: true, isPrivate: true)
        case .webview:
            if let url = tabManager.selectedTab?.url,
               InternalURL(url)?.isErrorPage == true {
                updateInContentHomePanel(url)
            } else {
                showEmbeddedWebview()
            }
        }

        if toolbarHelper.shouldShowTabStrip(for: traitCollection) {
            topTabsViewController?.refreshTabs()
        }
        setupMicrosurvey()
    }

    func updateInContentHomePanel(_ url: URL?, focusUrlBar: Bool = false) {
        let isAboutHomeURL = url.flatMap { InternalURL($0)?.isAboutHomeURL } ?? false

        var errorPage: NativeErrorPageURL?
        if let url, let internalURL = InternalURL(url) {
            errorPage = NativeErrorPageURL(internalURL: internalURL)
        }

        if isAboutHomeURL {
            showEmbeddedHomepage(inline: true, isPrivate: tabManager.selectedTab?.isPrivate ?? false)
        } else if let errorPage, featureFlagsProvider.isEnabled(.nativeErrorPage) {
            showEmbeddedNativeErrorPage(errorPage)
        } else {
            showEmbeddedWebview()
        }

        if toolbarHelper.shouldShowTabStrip(for: traitCollection) {
            topTabsViewController?.refreshTabs()
        }
        setupMicrosurvey()
    }

    func showLibrary(panel: LibraryPanelType) {
        DispatchQueue.main.async {
            self.navigationHandler?.show(homepanelSection: panel.homepanelSection)
        }
    }

    // MARK: - SearchViewController

    fileprivate func createSearchControllerIfNeeded() {
        guard self.searchController == nil else { return }

        let isPrivate = tabManager.selectedTab?.isPrivate ?? false

        let trendingClient = TrendingSearchClient()

        let recentSearchProvider = DefaultRecentSearchProvider(historyStorage: profile.places)

        searchTelemetry.resetSearchSessionState()
        let searchViewModel = SearchViewModel(
            isPrivate: isPrivate,
            isBottomSearchBar: isBottomSearchBar,
            profile: profile,
            model: searchEnginesManager,
            tabManager: tabManager,
            trendingSearchClient: trendingClient,
            recentSearchProvider: recentSearchProvider,
            searchTelemetry: searchTelemetry
        )
        let searchController = SearchViewController(profile: profile,
                                                    viewModel: searchViewModel,
                                                    tabManager: tabManager)
        searchViewModel.searchEnginesManager = searchEnginesManager
        searchController.searchDelegate = self

        let searchLoader = SearchLoader(
            profile: profile,
            autocompleteView: addressToolbarContainer
        )
        searchLoader.addListener(searchViewModel)
        self.searchLoader = searchLoader

        self.searchController = searchController
        self.searchSessionState = .active
    }

    func showSearchController() {
        createSearchControllerIfNeeded()

        guard let searchController = self.searchController else { return }
        searchController.searchAccessPoint = pendingSearchAccessPoint ?? .default

        // If searchController is already presented only update the top and bottom anchors
        // based in `bottomSearchBar` position
        guard searchController.view.superview == nil else {
            updateSearchControllerConstraints()
            return
        }

        addChild(searchController)
        view.addSubview(searchController.view)
        searchController.view.translatesAutoresizingMaskIntoConstraints = false

        let topConstraint = searchController.view.topAnchor.constraint(equalTo: searchControllerTopAnchor)
        let bottomConstraint = searchController.view.bottomAnchor.constraint(equalTo: searchControllerBottomAnchor)
        searchControllerTopConstraint = topConstraint
        searchControllerBottomConstraint = bottomConstraint
        NSLayoutConstraint.activate([
            topConstraint,
            searchController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            searchController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomConstraint
        ])

        searchController.didMove(toParent: self)

        UIView.performWithoutAnimation { view.layoutIfNeeded() }
        searchController.animateAppearance()

        // We need to hide the Homepage content
        // from accessibility, otherwise it will
        // be read by VoiceOver when reading in the
        // Search Controller
        contentContainer.accessibilityElementsHidden = true
    }

    /// Updates `searchController.view`'s top and bottom constraints to match the current search bar position.
    private func updateSearchControllerConstraints() {
        guard let searchController, searchController.view.superview != nil else { return }

        searchControllerTopConstraint?.isActive = false
        searchControllerTopConstraint = searchController.view.topAnchor.constraint(
            equalTo: searchControllerTopAnchor
        )
        searchControllerTopConstraint?.isActive = true

        searchControllerBottomConstraint?.isActive = false
        searchControllerBottomConstraint = searchController.view.bottomAnchor.constraint(
            equalTo: searchControllerBottomAnchor
        )
        searchControllerBottomConstraint?.isActive = true
    }

    private func setupKeyboardBackdropConstraints(for backdrop: UIView?) {
        guard let backdrop else { return }
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            backdrop.topAnchor.constraint(equalTo: view.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    func hideSearchController() {
        privateModeDimmingView.removeFromSuperview()
        guard let searchController = self.searchController else { return }
        searchController.willMove(toParent: nil)
        searchController.view.removeFromSuperview()
        searchController.removeFromParent()
        searchControllerTopConstraint = nil
        searchControllerBottomConstraint = nil

        contentContainer.accessibilityElementsHidden = false
    }

    func destroySearchController() {
        hideSearchController()

        searchController = nil
        searchSessionState = nil
        searchLoader = nil

        contentContainer.accessibilityElementsHidden = false
    }

    private func deferOverlayContentPresentation(_ present: @escaping (BrowserViewController) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self, overlayManager.inOverlayMode else { return }
            present(self)
            // The keyboard and toolbar animations are in flight at this point. Lay the new content out
            // immediately, outside any animation block, so its first frame isn't animated in from the origin.
            UIView.performWithoutAnimation { view.layoutIfNeeded() }
        }
    }

    func finishEditingAndSubmit(_ url: URL, visitType: VisitType, forTab tab: Tab) {
        overlayManager.finishEditing(shouldCancelLoading: false)

        ConversionEventTracker().recordURILoadConversionEvent()

        if let nav = tab.loadRequest(URLRequest(url: url)) {
            self.recordNavigationInTab(tab, navigation: nav, visitType: visitType)
        }
    }

    func addBookmark(urlString: String, title: String? = nil, site: Site? = nil) {
        var title = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty {
            title = urlString
        }

        let shareItem = ShareItem(url: urlString, title: title)

        Task {
            await self.bookmarksSaver.createBookmark(url: shareItem.url, title: shareItem.title, position: 0)
        }

        var userData = [QuickActionInfos.tabURLKey: shareItem.url]
        if let title = shareItem.title {
            userData[QuickActionInfos.tabTitleKey] = title
        }
        QuickActionsImplementation().addDynamicApplicationShortcutItemOfType(.openLastBookmark,
                                                                             withUserData: userData,
                                                                             toApplication: .shared)
        showBookmarkToast(urlString: urlString, action: .add)
    }

    func removeBookmark(urlString: String, title: String?, site: Site? = nil) {
        profile.places.deleteBookmarksWithURL(url: urlString)
            .uponQueue(.main) { result in
                // FXIOS-13228 It should be safe to assumeIsolated here because of `.main` queue above
                MainActor.assumeIsolated {
                    guard result.isSuccess else { return }
                    Self.removeBookmarkShortcut(withBookmarksHandler: self.bookmarksHandler)
                }
            }
    }

    private func showBookmarkToast(urlString: String? = nil, title: String? = nil, action: BookmarkAction) {
        switch action {
        case .add:
            // Get the folder title using the recent bookmark folder pref
            // Special case for mobile folder since it's title is "mobile" and we want to display it as "Bookmarks"
            if let recentBookmarkFolderGuid = profile.prefs.stringForKey(PrefsKeys.RecentBookmarkFolder),
               recentBookmarkFolderGuid != BookmarkRoots.MobileFolderGUID {
                // Ensure the recentBookmarkFolderGuid exists in the places db
                profile.places.getBookmark(guid: recentBookmarkFolderGuid)
                    .uponQueue(.main) { result in
                        // FXIOS-13228 It should be safe to assumeIsolated here because of `.main` queue above
                        MainActor.assumeIsolated {
                            guard let bookmarkFolder = result.successValue as? BookmarkFolderData else {
                                self.showDefaultBookmarkToast(urlString: urlString)
                                return
                            }
                            let folderName = bookmarkFolder.title
                            let message = String(format: .Bookmarks.Menu.SavedBookmarkToastLabel, folderName)
                            self.showLegacyBookmarkToast(urlString: urlString, message: message)
                        }
                    }
            // If recent bookmarks folder is nil or the mobile (default) folder
            } else {
                showDefaultBookmarkToast(urlString: urlString)
            }
        }
    }

    private func showDefaultBookmarkToast(urlString: String?) {
        showLegacyBookmarkToast(
            urlString: urlString,
            message: .Bookmarks.Menu.SavedBookmarkToastDefaultFolderLabel
        )
    }

    /// This toast was tied into the legacy main menu, moved it to it's own function.
    /// New toasts should be piped through Redux.
    private func showLegacyBookmarkToast(urlString: String?, message: String) {
        let viewModel = ButtonToastViewModel(labelText: message,
                                             buttonText: .BookmarksEdit)
        let toast = ButtonToast(viewModel: viewModel,
                                theme: currentTheme()) { isButtonTapped in
            isButtonTapped ? self.openBookmarkEditPanel(urlString: urlString) : nil
        }
        show(toast: toast, duration: DispatchTimeInterval.milliseconds(8000))
    }

    /// This function opens a standalone bookmark edit view separate from library -> bookmarks panel -> edit bookmark.
    internal func openBookmarkEditPanel(urlString: String? = nil) {
        guard !profile.isShutdown, let urlString else { return }

        let bookmarksTelemetry = BookmarksTelemetry()
        bookmarksTelemetry.editBookmark(eventLabel: .addBookmarkToast)

        profile.places.getBookmarksWithURL(url: urlString)
            .uponQueue(.main) { result in
                // FXIOS-13228 It should be safe to assumeIsolated here because of `.main` queue above
                MainActor.assumeIsolated {
                    guard let bookmarkItem = result.successValue?.first,
                          let parentGuid = bookmarkItem.parentGUID else { return }

                    self.profile.places.getBookmark(guid: parentGuid)
                        .uponQueue(.main) { result in
                            // FXIOS-13228 It should be safe to assumeIsolated here because of `.main` queue above
                            MainActor.assumeIsolated {
                                guard let parentFolder = result.successValue as? BookmarkFolderData else { return }
                                self.navigationHandler?.showEditBookmark(parentFolder: parentFolder, bookmark: bookmarkItem)
                            }
                        }
                }
            }
    }

    override func accessibilityPerformMagicTap() -> Bool {
        let action = NavigationBrowserAction(
            navigationDestination: NavigationDestination(.readerMode),
            windowUUID: windowUUID,
            actionType: NavigationBrowserActionType.tapOnReaderMode
        )
        store.dispatch(action)
        return true
    }

    override func accessibilityPerformEscape() -> Bool {
        if overlayManager.inOverlayMode {
            overlayManager.cancelEditing(shouldCancelLoading: true)
            return true
        } else if let selectedTab = tabManager.selectedTab, selectedTab.canGoBack {
            selectedTab.goBack()
            return true
        }
        return false
    }

    private func updateToolbarAnimationStateIfNeeded() {
        let shouldAnimate = store.state.componentState(
            ToolbarState.self,
            for: .toolbar,
            window: windowUUID
        )?.shouldAnimate

        guard shouldAnimate == false else { return }
        store.dispatch(ToolbarModernAction.animationStateChanged(shouldAnimate: true), forWindowUUID: windowUUID)
    }

    // MARK: - Webview property changed

    override func observeValue(
        forKeyPath keyPath: String?,
        of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        guard let kp = keyPath,
              let path = KVOConstants(rawValue: kp),
              let webView = object as? WKWebView
        else {
            logger.log("BVC observeValue webpage unhandled KVO",
                       level: .info,
                       category: .webview,
                       description: "Unhandled KVO key: \(keyPath ?? "nil")")
            return
        }

        // Extract typed values before crossing isolation boundary (so we don't capture `change`).
        let newDouble = change?[.newKey] as? Double
        let newBool = change?[.newKey] as? Bool
        let newURL = change?[.newKey] as? URL

        ensureMainThread {
            guard let tab = self.tabManager[webView] else { return }

            switch path {
            case .estimatedProgress:
                self.handleEstimatedProgress(tab: tab, webView: webView, progress: newDouble)
            case .loading:
                self.handleLoading(isLoading: newBool, tab: tab)
            case .URL:
                self.handleURL(url: newURL, tab: tab, webView: webView)
            case .title:
                self.handleTitleChanged(tab: tab)
            case .canGoBack:
                self.handleCanGoBackChanged(tab: tab, canGoBack: newBool)
            case .canGoForward:
                self.handleCanGoForwardChanged(tab: tab, canGoForward: newBool)
            case .hasOnlySecureContent:
                self.handleHasOnlySecureContentChanged(webView: webView)
            default:
                assertionFailure("Unhandled KVO key: \(path.rawValue)")
            }
        }
    }

    private func handleEstimatedProgress(tab: Tab, webView: WKWebView, progress: Double?) {
        guard tab === tabManager.selectedTab else { return }
        let isLoadingDocument = tab.isDownloadingDocument()
        let isValidURL = if let url = webView.url {
            !InternalURL.isValid(url: url)
        } else {
            false
        }
        if isValidURL || isLoadingDocument {
            let progressValue = if let progress {
                progress
            } else {
                webView.estimatedProgress
            }
            addressToolbarContainer.updateProgressBar(progress: progressValue)
        } else {
            addressToolbarContainer.hideProgressBar()
        }
    }

    private func handleLoading(isLoading: Bool?, tab: Tab) {
        guard var loading = isLoading else { return }
        if let doc = tab.temporaryDocument {
            loading = doc.isDownloading
        }

        store.dispatch(ToolbarModernAction.websiteLoadingStateDidChange(isLoading: loading),
                       forWindowUUID: windowUUID)
    }

    private func handleURL(url: URL?, tab: Tab, webView: WKWebView) {
        // Special case for popups, do not show URL in the UI until we have loaded
        // All new popup webViews are created with "about:blank" url
        if tab.url?.absoluteString == "about:blank" && webView.url == nil {
            return
        }

        if let url, !url.isFxHomeUrl {
            updateToolbarAnimationStateIfNeeded()
        }

        // Security safety check (Bugzilla #1933079)
        if let internalURL = InternalURL(url), internalURL.isErrorPage, !internalURL.isAuthorized {
            tabManager.selectedTab?.webView?.load(URLRequest(url: URL(string: "about:blank")!))
            return
        }

        // To prevent spoofing, if the origins are equal update the UI always
        if tab.url?.origin == url?.origin {
            tab.url = url
            // Update UI to reflect the URL we have set the tab to
            if tab === tabManager.selectedTab {
                updateUIForReaderHomeStateForTab(tab)
            }

            // Catch history pushState navigation, but ONLY for same origin navigation,
            // for reasons above about URL spoofing risk.
            navigateInTab(tab: tab, webViewStatus: .url)
        } else {
            // If the origins are different, only set the tab url and update ui if the tabs current scheme is about
            // and we are done loading
            if tab === tabManager.selectedTab, tab.url?.displayURL?.scheme == "about", !tab.isLoading, let url {
                tab.url = url
                updateUIForReaderHomeStateForTab(tab)
            }
        }
    }

    private func handleTitleChanged(tab: Tab) {
        // Ensure that the tab title *actually* changed to prevent repeated calls
        // to navigateInTab(tab:) except when ReaderModeState is active
        // so that evaluateJavascriptInDefaultContentWorld() is called.
        guard let title = tab.title else { return }
        if !title.isEmpty {
            if title != tab.lastTitle {
                tab.lastTitle = title
                navigateInTab(tab: tab, webViewStatus: .title)
            } else {
                navigateIfReaderModeActive(currentTab: tab)
            }
        }
        TelemetryWrapper.recordEvent(category: .action, method: .navigate, object: .tab)
    }

    private func handleCanGoBackChanged(tab: Tab, canGoBack: Bool?) {
        guard tab === tabManager.selectedTab,
              let canGoBack
        else { return }
        dispatchBackForwardToolbarAction(canGoBack: canGoBack, windowUUID: windowUUID)
    }

    private func handleCanGoForwardChanged(tab: Tab, canGoForward: Bool?) {
        guard tab === tabManager.selectedTab,
              let canGoForward
        else { return }
        dispatchBackForwardToolbarAction(canGoForward: canGoForward, windowUUID: windowUUID)
    }

    private func handleHasOnlySecureContentChanged(webView: WKWebView) {
        store.dispatch(
            TrackingProtectionAction(windowUUID: windowUUID,
                                     actionType: TrackingProtectionActionType.updateConnectionStatus)
        )

        guard let selectedTabURL = tabManager.selectedTab?.url,
              let webViewURL = webView.url,
              selectedTabURL == webViewURL else { return }

        let isWebsiteMode = tabManager.selectedTab?.url?.isReaderModeURL == false
        store.dispatch(
            ToolbarModernAction.lockIconChanged(hasOnlySecureContent: webView.hasOnlySecureContent,
                                                isWebsiteMode: isWebsiteMode), forWindowUUID: windowUUID)
    }

    // MARK: - Update UI

    func updateUIForReaderHomeStateForTab(_ tab: Tab, focusUrlBar: Bool = false) {
        updateURLBarDisplayURL(tab)
        scrollController.showToolbars(animated: false)

        if let url = tab.url {
            if url.isReaderModeURL {
                showReaderModeBar(animated: false)
            } else {
                hideReaderModeBar(animated: false)
            }
        }
    }

    func updateReaderModeState(for tab: Tab?, readerModeState: ReaderModeState) {
        store.dispatch(ToolbarModernAction.readerModeStateDidChange(readerModeState: readerModeState),
                       forWindowUUID: windowUUID)

        if isSummarizerToolbarFeatureEnabled {
            let action = ToolbarMiddlewareAction(
                windowUUID: windowUUID,
                actionType: ToolbarMiddlewareActionType.loadSummaryState
            )
            store.dispatch(action)
        } else {
            store.dispatch(ToolbarModernAction.canSummarizeDidChange(canSummarize: false),
                           forWindowUUID: windowUUID)
        }
    }

    /// Updates the URL bar text and button states.
    /// Call this whenever the page URL changes.
    fileprivate func updateURLBarDisplayURL(_ tab: Tab) {
        var safeListedURLImageName: String? {
            return (tab.contentBlocker?.status == .safelisted) ?
            StandardImageIdentifiers.Small.notificationDotFill : nil
        }

        let isShowingNavigationToolbar = toolbarHelper.shouldShowNavigationToolbar(for: traitCollection)
        let hasOnlySecureContent = tab.webView?.hasOnlySecureContent
        let isWebsiteMode = hasOnlySecureContent == nil ? nil : tab.url?.isReaderModeURL == false

        // TODO: Move resolving the default translation configuration to the middleware with other Translation fixes
        let translationConfiguration = tab.translationConfiguration ?? TranslationConfiguration(
            prefs: profile.prefs,
            isUserSettingEnabled: store.state.componentState(ToolbarState.self,
                                                             for: .toolbar,
                                                             window: windowUUID)?.isTranslationsEnabled ?? true)

        let configuration = URLDidChangeConfiguration(url: tab.url?.displayURL,
                                                      isPrivate: tab.isPrivate,
                                                      isShowingNavigationToolbar: isShowingNavigationToolbar,
                                                      canGoBack: tab.canGoBack,
                                                      canGoForward: tab.canGoForward,
                                                      hasOnlySecureContent: hasOnlySecureContent,
                                                      scrollOffset: scrollController.contentOffset,
                                                      safeListedURLImageName: safeListedURLImageName,
                                                      isWebsiteMode: isWebsiteMode,
                                                      translationConfiguration: translationConfiguration)
        store.dispatch(ToolbarModernAction.urlDidChange(configuration: configuration), forWindowUUID: windowUUID)

        // update the background view to ensure translucency is displayed correctly
        applyTheme()
    }

    func didSubmitSearchText(_ text: String) {
        guard let currentTab = tabManager.selectedTab else { return }

        if let url = urlFormatter.getURL(entry: text) {
            // The user entered a URL, so use it.
            finishEditingAndSubmit(url, visitType: VisitType.typed, forTab: currentTab)
            return
        }

        submitSearchText(text, forTab: currentTab)
    }

    // MARK: - Handle navigation

    private func executeNavigationAndDisplayActions() {
        guard let state = browserViewControllerLens?.browserViewControllerState else { return }

        switch state {
        case _ where state.navigateTo != nil:
            handleNavigationActions(for: state)
        case _ where state.displayView != nil:
            handleDisplayActions(for: state)
        case _ where state.navigationDestination != nil:
            guard let destination = state.navigationDestination else { return }
            handleNavigation(to: destination)
            // clear the navigation state for BrowserViewControllerState to make diffing works for subsequent navigations.
            store.dispatch(
                NavigationBrowserAction(
                    navigationDestination: destination,
                    windowUUID: windowUUID,
                    actionType: NavigationBrowserActionType.navigationDestinationHandled
                )
            )
        default: break
        }
    }

    private func dispatchBackForwardToolbarAction(canGoBack: Bool? = nil,
                                                  canGoForward: Bool? = nil,
                                                  windowUUID: UUID) {
        // Skip when both values are nil, there is nothing to update. If only one is set, the
        // reducer keeps the current state for the other.
        guard canGoBack != nil || canGoForward != nil else { return }

        let action = ToolbarModernAction.backForwardButtonStateChanged(canGoBack: canGoBack, canGoForward: canGoForward)
        store.dispatch(action, forWindowUUID: windowUUID)
    }

    /// Used to handle general navigation for views that can be presented from multiple places
    private func handleNavigation(to type: NavigationDestination) {
        switch type.destination {
        case .bookmarksPanel:
            navigationHandler?.show(homepanelSection: .bookmarks)
        case .contextMenu:
            guard let configuration = type.contextMenuConfiguration else {
                logger.log(
                    "configuration should not be nil when navigating for a context menu type",
                    level: .warning,
                    category: .coordinator
                )
                return
            }
            navigationHandler?.showContextMenu(for: configuration)
        case .trackingProtectionSettings:
            navigationHandler?.show(settings: .contentBlocker)
        case .trackerBlockerSheet:
            navigationHandler?.showTrackerBlockerSheet()
        case .settings(let section):
            navigationHandler?.show(settings: section)
        case .link:
            guard let url = type.url, let visitType = type.visitType else {
                logger.log(
                    "url or visitType should not be nil when navigating for a link type, instead received \(String(describing: type.url)) and \(String(describing: type.visitType))",
                    level: .warning,
                    category: .coordinator
                )
                return
            }
            navigationHandler?.navigateFromHomePanel(
                to: url,
                visitType: visitType,
                isGoogleTopSite: type.isGoogleTopSite ?? false
            )
        case .newTab:
            guard let url = type.url, let isPrivate = type.isPrivate, let selectNewTab = type.selectNewTab else {
                logger.log("all params need to be set to properly create a new tab", level: .warning, category: .coordinator)
                return
            }
            navigationHandler?.openInNewTab(url: url, isPrivate: isPrivate, selectNewTab: selectNewTab)
        case .searchQuery(let query):
            handle(query: query, isPrivate: type.isPrivate ?? false, shouldOpenNewTab: type.selectNewTab ?? true)
        case .shareSheet(let config):
            navigationHandler?.showShareSheet(
                shareType: config.shareType,
                shareMessage: config.shareMessage,
                sourceView: config.sourceView,
                sourceRect: config.sourceRect,
                toastContainer: config.toastContainer,
                popoverArrowDirection: config.popoverArrowDirection
            )
        case .summarizer(let config, let trigger):
            navigationHandler?.showSummarizePanel(trigger, config: config)
        case .tabTray(let panelType):
            navigationHandler?.showTabTray(selectedPanel: panelType)
        case .homepageZeroSearch:
            store.dispatch(
                GeneralBrowserAction(
                    windowUUID: windowUUID,
                    actionType: GeneralBrowserActionType.enteredZeroSearchScreen)
            )
            overlayManager.openNewTab(url: nil, newTabSettings: .topSites)
        case .zeroSearch:
            deferOverlayContentPresentation { $0.showZeroSearchView() }
        case .shortcutsLibrary:
            navigationHandler?.showShortcutsLibrary()
        case .quickAnswers(let transitionType):
            navigationHandler?.showQuickAnswers(transitionType: transitionType)
        case .foxDash:
            navigationHandler?.showFoxDash()
        case .privacyNoticeLink(let url):
            navigationHandler?.showPrivacyNoticeLink(url: url)
        case .certificatesFromErrorPage:
            handleCertificatesFromErrorPage(for: type)
        case .nativeErrorPageLearnMore:
            guard let url = type.url else {
                logger.log(
                    "url should not be nil when navigating for nativeErrorPageLearnMore",
                    level: .warning,
                    category: .coordinator
                )
                return
            }
            navigationHandler?.openLearnMoreFromNativeErrorPage(url: url)
        case .readerMode:
            toggleReaderMode()
        }
    }

    private func handleCertificatesFromErrorPage(for type: NavigationDestination) {
        guard let errorPageURL = type.errorPageURL,
              let originalURL = type.url else {
            logger.log(
                "errorPageURL or url should not be nil when navigating for certificatesFromErrorPage",
                level: .warning,
                category: .coordinator
            )
            return
        }
        navigationHandler?.showCertificatesFromErrorPage(
            errorPageURL: errorPageURL,
            originalURL: originalURL
        )
    }

    private func handleDisplayActions(for state: BrowserViewControllerState) {
        guard let displayState = state.displayView else { return }

        switch displayState {
        case .backForwardList:
            navigationHandler?.showBackForwardList()
        case .trackingProtectionDetails:
            navigationHandler?.showEnhancedTrackingProtection(sourceView: state.buttonTapped ?? addressToolbarContainer)
        case .menu:
            didTapOnMenu(button: state.buttonTapped)
        case .tabTray:
            updateZoomPageBarVisibility(visible: false)
            focusOnTabSegment()
            store.dispatch(ToolbarModernAction.animationStateChanged(shouldAnimate: false), forWindowUUID: windowUUID)
        case .share:
            // User tapped the Share button in the toolbar
            guard let button = state.buttonTapped else { return }
            shareSelectedTab(fromShareButton: button)
        case .readerModeLongPressAction:
            _ = toggleReaderModeLongPressAction()
        case .passwordGenerator:
            if let tab = tabManager.selectedTab, let frameContext = state.frameContext {
                navigationHandler?.showPasswordGenerator(tab: tab, frameContext: frameContext)
            }
        case .translationLanguagePicker(let data):
            presentTranslationLanguagePicker(data: data, sourceButton: state.buttonTapped)
        case .googleLensPhotoPicker:
            navigationHandler?.showGoogleLensPhotoPicker()
        case .googleLensCamera:
            navigationHandler?.showGoogleLensCamera()
        case .vpnFailureAlert:
            navigationHandler?.showVPNFailureAlert()
        case .vpnDataLimitAlert(let dataLimitBytes):
            navigationHandler?.showVPNDataLimitAlert(dataLimitBytes: dataLimitBytes)
        case .vpnLocationUnavailableAlert:
            navigationHandler?.showVPNLocationUnavailableAlert()
        case .vpnConnectionFailedAlert:
            navigationHandler?.showVPNConnectionFailedAlert()
        case .vpnLaunchReconnectFailedAlert:
            navigationHandler?.showVPNLaunchReconnectFailedAlert()
        }
    }

    private func handleNavigationActions(for state: BrowserViewControllerState) {
        guard let navigationState = state.navigateTo else { return }
        updateZoomPageBarVisibility(visible: false)

        switch navigationState {
        case .home:
            didTapOnHome()
        case .back:
            didTapOnBack()
            startNavigationButtonDoubleTapTimer()
        case .forward:
            didTapOnForward()
            startNavigationButtonDoubleTapTimer()
        case .reloadNoCache:
            tabManager.selectedTab?.reload(bypassCache: true)
        case .reload:
            tabManager.selectedTab?.reload()
        case .loadURL(let url):
            tabManager.selectedTab?.loadRequest(URLRequest(url: url))
        case .stopLoading:
            tabManager.selectedTab?.stop()
            // There is an edge case in which calling stop on the webView doesn't update webView's isLoading var.
            // To make sure we show the correct button change toolbar state directly when the user stops loading
            // the website.
            store.dispatch(ToolbarModernAction.websiteLoadingStateDidChange(isLoading: false),
                           forWindowUUID: windowUUID)
            addressToolbarContainer.updateProgressBar(progress: 0.0)
        case .newTab:
            willNavigateAway(from: tabManager.selectedTab)
            topTabsDidPressNewTab(tabManager.selectedTab?.isPrivate ?? false)
            recordVisitManager.resetRecording()
        }
    }

    private func navigateIfReaderModeActive(currentTab: Tab) {
        if let readerMode = currentTab.getContentScript(name: ReaderMode.name()) as? ReaderMode {
            if readerMode.state == .active {
                navigateInTab(tab: currentTab, webViewStatus: .title)
            }
        }
    }

    /// Presents an action sheet allowing the user to pick a translation target language.
    /// If the page is already translated, the sheet shows a "Show Original" option to restore the page.
    /// - Parameters:
    ///   - data: The language picker configuration including available language codes, translation state,
    ///           and the BCP 47 language code the page was translated to (if any).
    ///   - sourceButton: The button to anchor the popover on iPad.
    private func presentTranslationLanguagePicker(
        data: TranslationLanguagePickerData,
        sourceButton: UIButton?
    ) {
        let alert = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)

        if data.isTranslated, let langCode = data.translatedToLanguage {
            configureShowOriginalHeader(for: alert, languageCode: langCode)
        } else {
            alert.title = .Translations.LanguagePicker.Title
        }

        data.languages.forEach { code in
            let native = (Locale(identifier: code).localizedString(forIdentifier: code) ?? code).localizedCapitalized
            let localized = (Locale.current.localizedString(forIdentifier: code) ?? code).localizedCapitalized
            let title = native == localized ? native : "\(native) (\(localized))"
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                store.dispatch(TranslationLanguageSelectedAction(
                    windowUUID: windowUUID,
                    targetLanguage: code,
                    actionType: TranslationsActionType.didSelectTargetLanguage
                ))
            })
        }

        alert.addAction(UIAlertAction(
            title: .Translations.LanguagePicker.PreferredLanguagesTitle,
            style: .default
        ) { [weak self] _ in
            guard let self else { return }
            store.dispatch(NavigationBrowserAction(
                navigationDestination: NavigationDestination(.settings(.translation)),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnSettingsSection
            ))
        })

        if #available(iOS 26, *), sourceButton != nil {
        } else {
            alert.addAction(UIAlertAction(title: .CancelString, style: .cancel))
        }

        let setupPopover = { [weak self] in
            guard let self, let popover = alert.popoverPresentationController else { return }
            popover.delegate = self
            if let sourceButton {
                popover.sourceView = sourceButton
                popover.sourceRect = sourceButton.bounds
                popover.permittedArrowDirections = [.up, .down]
            } else if #unavailable(iOS 26) {
                popover.sourceView = view
                popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
        }

        setupPopover()

        if alert.popoverPresentationController != nil {
            displayedPopoverController = alert
            updateDisplayedPopoverProperties = setupPopover
        }

        alert.applyNovaActionTint(themeManager.getCurrentTheme(for: windowUUID))
        present(alert, animated: true)
    }

    private func configureShowOriginalHeader(
        for alert: UIAlertController,
        languageCode: String
    ) {
        let langName = Locale.current.localizedString(forIdentifier: languageCode) ?? languageCode
        alert.title = String(format: .Translations.LanguagePicker.PageTranslatedTitle, langName)
        let showOriginalAction = UIAlertAction(
            title: .Translations.LanguagePicker.ShowOriginal,
            style: .default
        ) { [weak self] _ in
            guard let self else { return }
            store.dispatch(ToolbarMiddlewareAction(
                buttonType: .translate,
                gestureType: .tap,
                windowUUID: windowUUID,
                actionType: ToolbarMiddlewareActionType.didTapButton
            ))
        }
        alert.addAction(showOriginalAction)
        alert.preferredAction = showOriginalAction
    }

    func didTapOnHome() {
        guard browserViewControllerLens?.browserViewControllerState.navigateTo == .home else { return }

        let page = NewTabAccessors.getHomePage(self.profile.prefs)
        if page == .homePage, let homePageURL = HomeButtonHomePageAccessors.getHomePage(self.profile.prefs) {
            tabManager.selectedTab?.loadRequest(PrivilegedRequest(url: homePageURL) as URLRequest)
        } else if let homePanelURL = page.url {
            tabManager.selectedTab?.loadRequest(PrivilegedRequest(url: homePanelURL) as URLRequest)
        }
        TelemetryWrapper.recordEvent(category: .action, method: .tap, object: .home)
    }

    func didTapOnBack() {
        // This code snippet addresses an issue related to navigation between pages in the same tab FXIOS-7309.
        // Specifically, it checks if the URL bar is not currently focused (`!focusUrlBar`) and if it is
        // operating in an overlay mode (`urlBar.inOverlayMode`).
        dismissUrlBar()
        tabManager.selectedTab?.goBack()
    }

    func didTapOnForward() {
        // This code snippet addresses an issue related to navigation between pages in the same tab FXIOS-7309.
        // Specifically, it checks if the URL bar is not currently focused (`!focusUrlBar`) and if it is
        // operating in an overlay mode (`urlBar.inOverlayMode`).
        dismissUrlBar()
        tabManager.selectedTab?.goForward()
    }

    func didTapOnMenu(button: UIButton?) {
        // Ensure that any keyboards or spinners are dismissed before presenting the menu
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )

        logger.log("Show MainMenu button tapped", level: .info, category: .mainMenu)
        navigationHandler?.showMainMenu()
    }

    func toggleReaderMode() {
        guard let tab = tabManager.selectedTab,
              let readerMode = tab.getContentScript(name: ReaderMode.name()) as? ReaderMode
        else { return }

        switch readerMode.state {
        case .available:
            enableReaderMode()
        case .active:
            disableReaderMode()
        case .unavailable:
            break
        }
    }

    func toggleReaderModeLongPressAction() -> Bool {
        guard let tab = tabManager.selectedTab,
              let url = tab.url?.displayURL
        else {
            UIAccessibility.post(
                notification: UIAccessibility.Notification.announcement,
                argument: String.ReaderModeAddPageGeneralErrorAccessibilityLabel
            )

            return false
        }

        let result = profile.readingList.createRecordWithURL(
            url.absoluteString,
            title: tab.title ?? "",
            addedBy: UIDevice.current.name
        )

        switch result.value {
        case .success:
            UIAccessibility.post(
                notification: UIAccessibility.Notification.announcement,
                argument: String.ReaderModeAddPageSuccessAcessibilityLabel
            )
            showPlainToast(message: .ShareAddToReadingListDone)
        case .failure:
            UIAccessibility.post(
                notification: UIAccessibility.Notification.announcement,
                argument: String.ReaderModeAddPageMaybeExistsErrorAccessibilityLabel
            )
        }

        return true
    }

    /// Shares the currently selected tab via the share sheet.
    /// - Parameter sourceView: The button to which the share sheet popover will point (iPad).
    func shareSelectedTab(fromShareButton sourceView: UIView) {
        // We share the tab's displayURL to make sure we don't share reader mode localhost URLs
        guard let selectedTab = tabManager.selectedTab,
              let tabUrl = selectedTab.canonicalURL?.displayURL else {
            assertionFailure("Tried to share with no selected tab or URL")
            return
        }

        /// Note: If the user is viewing a _downloaded_ (not online) PDF in the browser, then the current tab's URL will
        /// have a `file://` scheme.
        navigationHandler?.showShareSheet(
            shareType: .tab(url: tabUrl, tab: selectedTab),
            shareMessage: nil,
            sourceView: sourceView,
            sourceRect: nil,
            toastContainer: contentContainer,
            popoverArrowDirection: isBottomSearchBar ? .down : .up)
    }

    func focusOnTabSegment() {
        let isPrivateTab = tabManager.selectedTab?.isPrivate ?? false
        let segmentToFocus = isPrivateTab ? TabTrayPanelType.privateTabs : TabTrayPanelType.tabs
        showTabTray(focusedSegment: segmentToFocus)
    }

    /// When the trait collection changes the top taps display might have to change
    /// This requires an update of the toolbars.
    private func updateToolbarStateTraitCollectionIfNecessary(_ newCollection: UITraitCollection) {
        let showTopTabs = toolbarHelper.shouldShowTabStrip(for: newCollection)
        let showNavToolbar = toolbarHelper.shouldShowNavigationToolbar(for: newCollection)

        // Only dispatch action when the value of top tabs being shown is different from what is saved in the state
        // to avoid having the toolbar re-displayed
        guard let toolbarState = store.state.componentState(ToolbarState.self, for: .toolbar, window: windowUUID),
              toolbarState.isShowingTopTabs != showTopTabs || toolbarState.isShowingNavigationToolbar != showNavToolbar
        else { return }

        store.dispatch(
            ToolbarModernAction.traitCollectionDidChange(isShowingNavigationToolbar: showNavToolbar,
                                                         isShowingTopTabs: showTopTabs),
            forWindowUUID: windowUUID
        )
    }

    func dispatchAvailableContentHeightChangedAction() {
        // Avoid redundant state updates when neither calculated value changed.
        guard let browserViewControllerState = browserViewControllerLens?.browserViewControllerState,
           browserViewControllerState.browserViewType == .normalHomepage || contentContainer.hasHomepage,
           let homepageState = store.state.componentState(HomepageState.self, for: .homepage, window: windowUUID)
        else { return }

        // Account for the status bar overlay so spacer layout and scroll-view geometry describe
        // the same visible viewport.
        // Example: if the visible viewport is 800pt high and BVC contributes a 54pt overlay,
        // spacer calculations should use 746pt of usable homepage content height.
        let availableContentHeight = getAvailableHomepageContentHeight()
        let availableWallpaperHeight = getAvailableHomepageWallpaperHeight(availableContentHeight: availableContentHeight)

        guard homepageState.wallpaperState.availableContentHeight != availableContentHeight
              || homepageState.wallpaperState.availableWallpaperHeight != availableWallpaperHeight
        else { return }

        store.dispatch(
            HomepageAction(
                availableContentHeight: availableContentHeight,
                availableWallpaperHeight: availableWallpaperHeight,
                windowUUID: windowUUID,
                actionType: HomepageActionType.availableContentHeightDidChange
            )
        )
    }

    // Computes the height available for the homepage content to occupy when the address is not being edited.
    // This is accomplished by taking BVC's height and subtracting the height of all of it's immediate subviews
    // This is used to keep the homepage layout constant, such that it doesn't shift when the homepage's view size changes
    // eg when the address bar is tapped and the keyboard is presented
    private func getAvailableHomepageContentHeight() -> CGFloat {
        // We only have to worry about the bottom address bar when it is part of the homepage layout (can be presented
        // without the keyboard)
        var addressBarHeight = isHomepageSearchBarReplacingAddressBar ? 0 : overKeyboardContainer.frame.height

        // The overKeyboardContainer typically just contains the bottom address bar, but when editing, also contains a
        // keyboard-sized spacer that we must ignore (since we don't want it to affect the homepage layouts height)
        if isBottomSearchBar && !isHomepageSearchBarReplacingAddressBar {
            let keyboardHeight = keyboardState?.intersectionHeightForView(view) ?? 0
            let keyboardSpacerHeight = keyboardHeight > 0 ? getKeyboardSpacerHeight(keyboardHeight: keyboardHeight) : 0
            addressBarHeight -= keyboardSpacerHeight
        }

        // Subtracts all of BVC's immediate subviews to get the space left to allocate to the homepage.
        return view.frame.height - statusBarOverlay.frame.height
                                 - bottomContentStackView.frame.height
                                 - bottomContainer.frame.height
                                 - addressBarHeight
    }

    private func getAvailableHomepageWallpaperHeight(availableContentHeight: CGFloat) -> CGFloat {
        guard let window = view.window else {
            // Fallback before window attachment, this gets corrected on the next layout/state update.
            let topOffset = shouldPinContentContainerToScreenTop
                ? statusBarOverlay.frame.height
                : contentContainer.frame.origin.y
            return availableContentHeight + topOffset
        }

        // Homepage pins wallpaper to window top, so add back the top space excluded from content height.
        let topOffset = shouldPinContentContainerToScreenTop
            ? statusBarOverlay.frame.height
            : contentContainer.convert(CGPoint.zero, to: window).y
        return availableContentHeight + topOffset
    }

    func showTabTray(withFocusOnUnselectedTab tabToFocus: Tab? = nil,
                     focusedSegment: TabTrayPanelType? = nil) {
        updateFindInPageVisibility(isVisible: false)
        (contentContainer.contentController as? HomepageViewController)?.stopScrollingAndSaveVerticalScrollOffset()

        let isPrivateTab = tabManager.selectedTab?.isPrivate ?? false
        let selectedSegment: TabTrayPanelType = focusedSegment ?? (isPrivateTab ? .privateTabs : .tabs)
        navigationHandler?.showTabTray(selectedPanel: selectedSegment)
    }

    func submitSearchText(_ text: String, forTab tab: Tab) {
        let accessPoint = pendingSearchAccessPoint ?? .default
        guard let engine = searchEnginesManager.defaultEngine,
              let searchURL = engine.searchURLForQuery(text, accessPoint: accessPoint)
        else {
            DefaultLogger.shared.log("Error handling URL entry: \"\(text)\".", level: .warning, category: .tabs)
            return
        }

        ConversionActivityLogger().recordSearchedToday()

        Experiments.events.recordEvent(BehavioralTargetingEvent.performedSearch)

        searchTelemetry.recordSearchCount(engineTelemetryID: engine.telemetryID(for: accessPoint), location: .actionBar)
        searchTelemetry.shouldSetUrlTypeSearch = true

        finishEditingAndSubmit(searchURL, visitType: VisitType.typed, forTab: tab)

        dispatchSubmitSearchTermAction(with: searchURL, searchTerm: text, isPrivateMode: tab.isPrivate)
    }

    private func dispatchSubmitSearchTermAction(with searchURL: URL, searchTerm: String, isPrivateMode: Bool) {
        guard isRecentSearchEnabled else { return }

        let action = RecentSearchModernAction.didSubmitSearchTerm(searchURL: searchURL,
                                                                  searchTerm: searchTerm,
                                                                  isPrivateMode: isPrivateMode)
        store.dispatch(action, forWindowUUID: windowUUID)
    }

    // Extract frame information from navigation action
    // This method can be overridden in tests to avoid WKFrameInfo mocking issues
    public func isMainFrameNavigation(_ navigationAction: WKNavigationAction) -> Bool {
        return navigationAction.targetFrame?.isMainFrame ?? false
    }

    // MARK: Opening New Tabs

    /// ⚠️ !! WARNING !! ⚠️
    /// This function opens up x number of new tabs in the background.
    /// This is meant to test memory overflows with tabs on a device.
    /// DO NOT USE unless you're explicitly testing this feature.
    /// It should only be used from the debug menu.
    func debugOpen(numberOfNewTabs: Int?, at url: URL) {
        guard let numberOfNewTabs = numberOfNewTabs,
              numberOfNewTabs > 0
        else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(500), execute: {
            store.dispatch(
                TabPanelViewModernAction.addNewTab(ofType: .normal),
                forWindowUUID: self.windowUUID
            )

            self.debugOpen(numberOfNewTabs: numberOfNewTabs - 1, at: url)
        })
    }

    func presentSignInViewController(_ fxaOptions: FxALaunchParams,
                                     flowType: FxAPageType = .emailLoginFlow,
                                     referringPage: ReferringPage = .none) {
        let windowManager: WindowManager = AppContainer.shared.resolve()
        windowManager.postWindowEvent(event: .syncMenuOpened, windowUUID: windowUUID)
        let vcToPresent = FirefoxAccountSignInViewController.getSignInOrFxASettingsVC(
            fxaOptions,
            flowType: flowType,
            referringPage: referringPage,
            profile: profile,
            windowUUID: windowUUID
        )
        (vcToPresent as? FirefoxAccountSignInViewController)?.qrCodeNavigationHandler = navigationHandler
        presentThemedViewController(navItemLocation: .Left,
                                    navItemText: .Close,
                                    vcBeingPresented: vcToPresent,
                                    topTabsVisible: UIDevice.current.userInterfaceIdiom == .pad)
    }

    func presentPairingViewController(_ pairingURL: URL) {
        // Without an account manager the web view never loads its first page, so the modal would
        // present empty with no error and no way out. A cold-launch deep link can arrive before the
        // account manager finishes initializing, so wait for it rather than dropping the route.
        pairingWaitToken = AppEventQueue.wait(for: .accountManagerInitialized) { [weak self] in
            ensureMainThread { [weak self] in
                self?.pairingWaitToken = nil
                self?.presentPairingWebView(pairingURL)
            }
        }
    }

    private func presentPairingWebView(_ pairingURL: URL) {
        guard profile.rustFxA.accountManager != nil else {
            logger.log("Cannot present the pairing flow without an account manager",
                       level: .warning,
                       category: .sync)
            return
        }

        let viewController = FxAWebViewController(
            pageType: .pairingV2(url: pairingURL),
            profile: profile,
            dismissalStyle: .dismiss,
            deepLinkParams: FxALaunchParams(entrypoint: .fxaDeepLinkNavigation, query: [:])
        )
        presentThemedViewController(
            navItemLocation: .Left,
            navItemText: .Close,
            vcBeingPresented: viewController,
            topTabsVisible: UIDevice.current.userInterfaceIdiom == .pad
        )
    }

    // MARK: - Handle Deeplink open URL / query

    func handle(query: String,
                isPrivate: Bool,
                shouldOpenNewTab: Bool = true,
                options: Set<Route.SearchOptions>? = nil) {
        cancelEditMode()
        if shouldOpenNewTab {
            openBlankNewTab(focusLocationField: false, isPrivate: isPrivate)
        }
        if options?.contains(.widgetSearch) == true {
            pendingSearchAccessPoint = .widget
        }
        openBrowser(searchTerm: query)
        pendingSearchAccessPoint = nil
    }

    func handle(url: URL?, isPrivate: Bool, options: Set<Route.SearchOptions>? = nil) {
        navigationHandler?.popToBVC()
        cancelEditMode()
        if url == nil, options?.contains(.widgetSearch) == true {
            pendingSearchAccessPoint = .widget
        }
        if let url {
            switchToTabForURLOrOpen(url, isPrivate: isPrivate)
        } else {
            let isFocusLocationTextFieldOption = options?.contains(.focusLocationField) == true
            let isForceNewTabOption = options?.contains(.forceNewTab) == true
            // Avoid race condition; if we're restoring tabs, wait to process URL until completed. [FXIOS-14406]
            // Wait for tabs restoration because we need the `selectedTab`.
            // The `selectedTab` is `nil` when open firefox from a widget.
            guard let selectedTab = tabManager.selectedTab, !tabManager.isRestoringTabs else {
                AppEventQueue.wait(for: [.tabRestoration(tabManager.windowUUID)]) { [weak self] in
                    ensureMainThread { [weak self] in
                        guard let self, let selectedTab = self.tabManager.selectedTab else { return }
                        self.handle(selectedTab, isPrivate, isFocusLocationTextFieldOption, isForceNewTabOption)
                    }
                }
                return
            }
            handle(selectedTab, isPrivate, isFocusLocationTextFieldOption, isForceNewTabOption)
        }
    }

    private func handle(
        _ selectedTab: Tab,
        _ isPrivate: Bool,
        _ isFocusLocationTextFieldOption: Bool,
        _ isForceNewTabOption: Bool
    ) {
        if !isForceNewTabOption && shouldFocusLocationTextField(for: selectedTab, isPrivate: isPrivate) {
            focusLocationTextField(forTab: selectedTab)
        } else {
            openBlankNewTab(
                focusLocationField: isFocusLocationTextFieldOption,
                isPrivate: isPrivate
            )
        }
    }

    func shouldFocusLocationTextField(for tab: Tab, isPrivate: Bool) -> Bool {
        guard tab.isPrivate == isPrivate else { return false }
        return tab.isFxHomeTab || tab.url == nil
    }

    func handle(url: URL?, tabId: String, isPrivate: Bool = false) {
        cancelEditMode()
        if let url {
            switchToTabForURLOrOpen(url, uuid: tabId, isPrivate: isPrivate)
        } else {
            openBlankNewTab(focusLocationField: true, isPrivate: isPrivate)
        }
    }

    // MARK: - Toolbar Refactor Deeplink Helper Method.
    private func cancelEditMode() {
        store.dispatch(ToolbarModernAction.cancelEdit(url: nil), forWindowUUID: windowUUID)
    }

    func closeAllPrivateTabs() {
        tabManager.removeTabs(tabManager.privateTabs)
        guard let tab = mostRecentTab(inTabs: tabManager.normalTabs) else {
            tabManager.selectTab(tabManager.addTab())
            return
        }
        tabManager.selectTab(tab)
    }

    func switchToTabForURLOrOpen(
        _ url: URL,
        uuid: String? = nil,
        isPrivate: Bool = false
    ) {
        // Avoid race condition; if we're restoring tabs, wait to process URL until completed. [FXIOS-10916]
        guard !tabManager.isRestoringTabs else {
            AppEventQueue.wait(for: .tabRestoration(tabManager.windowUUID)) { [weak self] in
                ensureMainThread { [weak self] in
                    self?.switchToTabForURLOrOpen(
                        url,
                        uuid: uuid,
                        isPrivate: isPrivate
                    )
                }
            }
            return
        }

        navigationHandler?.popToBVC()
        guard !isShowingJSPromptAlert() else {
            tabManager.addTab(URLRequest(url: url), isPrivate: isPrivate)
            return
        }

        if let uuid = uuid, let tab = tabManager.getTabForUUID(uuid: uuid) {
            tabManager.selectTab(tab)
        } else if let tab = tabManager.getTabForURL(url) {
            tabManager.selectTab(tab)
        } else {
            openURLInNewTab(url, isPrivate: isPrivate)
        }
    }

    @discardableResult
    func openURLInNewTab(_ url: URL?, isPrivate: Bool = false) -> Tab {
        let request: URLRequest?
        if let url = url {
            request = URLRequest(url: url)
        } else {
            request = nil
            logger.log("No request for openURLInNewTab", level: .debug, category: .tabs)
        }

        let tab = tabManager.addTab(request, isPrivate: isPrivate)
        tabManager.selectTab(tab)
        return tab
    }

    func focusLocationTextField(forTab tab: Tab?, setSearchText searchText: String? = nil) {
        mainQueue.asyncAfter(deadline: .now() + .milliseconds(400)) { [weak self] in
            ensureMainThread {
                // Without a delay, the text field fails to become first responder
                // Check that the newly created tab is still selected.
                // This let's the user spam the Cmd+T button without lots of responder changes.
                guard let self, tab == self.tabManager.selectedTab else { return }
                // A sheet that survives the deep link pop stays on top, and the keyboard would cover it.
                guard !(self.presentedViewController is PreventsDismissal) else { return }

                store.dispatch(ToolbarModernAction.didStartEditingUrl(searchTerm: searchText),
                               forWindowUUID: self.windowUUID)
            }
        }
    }

    func openNewTabFromMenu(focusLocationField: Bool, isPrivate: Bool) {
        overlayManager.openNewTab(url: nil, newTabSettings: newTabSettings)
        openBlankNewTab(focusLocationField: focusLocationField, isPrivate: isPrivate)
    }

    func openBlankNewTab(
        focusLocationField: Bool,
        isPrivate: Bool = false,
        searchFor searchText: String? = nil
    ) {
        navigationHandler?.popToBVC()
        guard !isShowingJSPromptAlert() else {
            tabManager.addTab(nil, isPrivate: isPrivate)
            return
        }

        let freshTab = openURLInNewTab(nil, isPrivate: isPrivate)
        if focusLocationField {
            focusLocationTextField(forTab: freshTab, setSearchText: searchText)
        }
    }

    func openSearchNewTab(isPrivate: Bool = false, _ text: String, accessPoint: SearchAccessPoint = .default) {
        navigationHandler?.popToBVC()

        guard let engine = searchEnginesManager.defaultEngine,
              let searchURL = engine.searchURLForQuery(text, accessPoint: accessPoint)
        else {
            DefaultLogger.shared.log("Error handling URL entry: \"\(text)\".", level: .warning, category: .tabs)
            return
        }

        openURLInNewTab(searchURL, isPrivate: isPrivate)
    }

    private func isShowingJSPromptAlert() -> Bool {
        return navigationController?.topViewController?.presentedViewController is JSPromptAlertController
    }

    fileprivate func recordVisitForLocationChange(_ tab: Tab, navigation: WKNavigation?) {
        let visitType = getVisitTypeForTab(tab, navigation: navigation) ?? .link
        let url = tab.url?.displayURL?.description ?? ""
        let visitObservation = VisitObservation(url: url, title: tab.title, visitType: visitType)
        recordVisitManager.recordVisit(visitObservation: visitObservation, isPrivateTab: tab.isPrivate)
    }

    /// Enum to represent the WebView observation or delegate that triggered calling `navigateInTab`
    enum WebViewUpdateStatus {
        case title
        case url
        case finishedNavigation
    }

    func navigateInTab(tab: Tab, to navigation: WKNavigation? = nil, webViewStatus: WebViewUpdateStatus) {
        tabManager.expireLoginAlerts()

        guard let webView = tab.webView else { return }

        // when navigating in a tab, if the tab's mime type is pdf, we should:
        // - scroll to top
        // - set readermode state to unavailable
        if tab.mimeType == MIMEType.PDF {
            tab.shouldScrollToTop = true
            updateReaderModeState(for: tab, readerModeState: .unavailable)
        }

        if let url = webView.url {
            if (!InternalURL.isValid(url: url) || url.isReaderModeURL) && !url.isFileURL {
                recordVisitForLocationChange(tab, navigation: navigation)
                tab.readabilityResult = nil
                webView.evaluateJavascriptInDefaultContentWorld(
                    "\(ReaderModeInfo.namespace.rawValue).checkReadability()"
                )
            }

            TabEvent.post(.didChangeURL(url), for: tab)
        }

        if webViewStatus == .finishedNavigation {
            let isSelectedTab = (tab == tabManager.selectedTab)
            if !isSelectedTab, let webView = tab.webView, tab.screenshot == nil {
                // To Screenshot a tab that is hidden we must add the webView,
                // then wait enough time for the webview to render.
                        webView.frame = contentContainer.frame
                        view.insertSubview(webView, at: 0)
                // This is kind of a hacky fix for Bug 1476637 to prevent webpages from focusing the
                // touch-screen keyboard from the background even though they shouldn't be able to.
                webView.resignFirstResponder()

                // We need a better way of identifying when webviews are finished rendering
                // There are cases in which the page will still show a loading animation or nothing
                // when the screenshot is being taken, depending on internet connection
                // Issue created: https://github.com/mozilla-mobile/firefox-ios/issues/7003
                let delayedTimeInterval = DispatchTimeInterval.milliseconds(500)
                DispatchQueue.main.asyncAfter(deadline: .now() + delayedTimeInterval) {
                    self.screenshotHelper.takeScreenshot(
                        tab,
                        windowUUID: self.windowUUID,
                        screenshotBounds: CGRect(
                            x: self.contentContainer.frame.origin.x,
                            y: -self.contentContainer.frame.origin.y,
                            width: self.view.frame.width,
                            height: self.view.frame.height
                        )
                    )
                    if webView.superview == self.view {
                        webView.removeFromSuperview()
                    }
                }
            }
        }
    }

    // MARK: Autofill

    private func creditCardInitialSetupTelemetry() {
        // Credit card autofill status telemetry
        let userDefaults = UserDefaults.standard
        let key = PrefsKeys.KeyAutofillCreditCardStatus
        // Default value is true for autofill credit card input
        let autofillStatus = userDefaults.value(forKey: key) as? Bool ?? true
        TelemetryWrapper.recordEvent(
            category: .information,
            method: .settings,
            object: .creditCardAutofillEnabled,
            extras: [
                TelemetryWrapper.ExtraKey.isCreditCardAutofillEnabled.rawValue: autofillStatus
            ]
        )

        // Credit card sync telemetry
        let hasSync = self.profile.hasAccount()
        logger.log("User has sync account setup \(hasSync)",
                   level: .debug,
                   category: .setup)

        guard hasSync, let syncManager = profile.syncManager else { return }
        let syncStatus = syncManager.checkCreditCardEngineEnablement()
        TelemetryWrapper.recordEvent(
            category: .information,
            method: .settings,
            object: .creditCardSyncEnabled,
            extras: [
                TelemetryWrapper.ExtraKey.isCreditCardSyncEnabled.rawValue: syncStatus
            ]
        )
    }

    private func autofillCreditCardSettingsUserDefaultIsEnabled() -> Bool {
        let userDefaults = UserDefaults.standard
        let keyCreditCardAutofill = PrefsKeys.KeyAutofillCreditCardStatus

        return (userDefaults.object(forKey: keyCreditCardAutofill) as? Bool ?? true)
    }

    private func addressAutofillSettingsUserDefaultsIsEnabled() -> Bool {
        let userDefaults = UserDefaults.standard
        let keyAddressAutofill = PrefsKeys.KeyAutofillAddressStatus

        return (userDefaults.object(forKey: keyAddressAutofill) as? Bool ?? true)
    }

    private func autofillSetup(_ tab: Tab, didCreateWebView webView: WKWebView) {
        let formAutofillHelper = FormAutofillHelper(tab: tab)
        tab.addContentScript(formAutofillHelper, name: FormAutofillHelper.name())

        // Closure to handle found field values for credit card and address fields
        formAutofillHelper.foundFieldValues = { [weak self, weak tab, weak webView] fieldValues, type, frame in
            guard let self, let tabWebView = tab?.webView else { return }

            // Handle different field types
            switch fieldValues.fieldValue {
            case .address:
                handleFoundAddressFieldValue(type: type,
                                             tabWebView: tabWebView,
                                             webView: webView,
                                             frame: frame)
            case .creditCard:
                handleFoundCreditCardFieldValue(fieldValues: fieldValues,
                                                type: type,
                                                tabWebView: tabWebView,
                                                webView: webView,
                                                frame: frame)
            }
        }
    }

    private func handleFoundAddressFieldValue(type: FormAutofillPayloadType?,
                                              tabWebView: TabWebView,
                                              webView: WKWebView?,
                                              frame: WKFrameInfo?,
                                              localeProvider: LocaleProvider = SystemLocaleProvider()) {
        guard addressAutofillSettingsUserDefaultsIsEnabled(),
              AddressLocaleFeatureValidator.isValidRegion(for: localeProvider.regionCode()),
              // FXMO-376: Phase 2 let addressPayload = fieldValues.fieldData as? UnencryptedAddressFields,
              let type = type else { return }

        // Handle address form filling or capturing
        switch type {
        case .fillAddressForm:
            displayAddressAutofillAccessoryView(tabWebView: tabWebView)
        case .captureAddressForm:
            // FXMO-376: No action needed for capturing address form as this is for Phase 2
            break
        default:
            break
        }

        tabWebView.accessoryView.savedAddressesClosure = { [weak self, weak webView] in
            DispatchQueue.main.async {
                webView?.resignFirstResponder()
                self?.navigationHandler?.showAddressAutofill(frame: frame)
            }
        }
    }

    private func handleFoundCreditCardFieldValue(fieldValues: AutofillFieldValuePayload,
                                                 type: FormAutofillPayloadType?,
                                                 tabWebView: TabWebView,
                                                 webView: WKWebView?,
                                                 frame: WKFrameInfo?) {
        guard let creditCardPayload = fieldValues.fieldData as? UnencryptedCreditCardFields,
              let type = type,
              autofillCreditCardSettingsUserDefaultIsEnabled() else { return }

        // Record telemetry for credit card form detection
        if type == .formInput {
            TelemetryWrapper.recordEvent(category: .action,
                                         method: .tap,
                                         object: .creditCardFormDetected)
        }

        // Handle different types of credit card interactions
        switch type {
        case .formInput:
            displayAutofillCreditCardAccessoryView(tabWebView: tabWebView)
        case .formSubmit:
            showCreditCardAutofillSheet(fieldValues: creditCardPayload)
        default:
            break
        }

        // Handle action when saved cards button is tapped
        handleSavedCardsButtonTap(tabWebView: tabWebView,
                                  webView: webView,
                                  frame: frame)
    }

    private func displayAutofillCreditCardAccessoryView(tabWebView: TabWebView) {
        profile.autofill.listCreditCards(completion: { cards, error in
            guard let cards = cards, !cards.isEmpty, error == nil else { return }
            DispatchQueue.main.async {
                tabWebView.accessoryView.reloadViewFor(AccessoryType.creditCard)
                tabWebView.reloadInputViews()
            }
        })
    }

    private func displayAddressAutofillAccessoryView(tabWebView: TabWebView) {
        profile.autofill.listAllAddresses(completion: { addresses, error in
            guard let addresses = addresses, !addresses.isEmpty, error == nil else { return }

            TelemetryWrapper.recordEvent(
                category: .action,
                method: .view,
                object: .addressAutofillPromptShown
            )
            DispatchQueue.main.async {
                tabWebView.accessoryView.reloadViewFor(AccessoryType.address)
                tabWebView.reloadInputViews()
            }
        })
    }

    /// Handles the action when the saved cards button is tapped on the tab web view.
    private func handleSavedCardsButtonTap(tabWebView: TabWebView, webView: WKWebView?, frame: WKFrameInfo?) {
        tabWebView.accessoryView.savedCardsClosure = { [weak self, weak webView] in
            DispatchQueue.main.async {
                webView?.resignFirstResponder()
                self?.authenticateSelectCreditCardBottomSheet(frame: frame)
            }
        }
    }

    private func authenticateSelectCreditCardBottomSheet(frame: WKFrameInfo? = nil) {
        appAuthenticator.getAuthenticationState { [unowned self] state in
            switch state {
            case .deviceOwnerAuthenticated:
                // Note: Since we are injecting card info, we pass on the frame
                // for special iframe cases
                self.navigationHandler?.showCreditCardAutofill(creditCard: nil,
                                                               decryptedCard: nil,
                                                               viewType: .selectSavedCard,
                                                               frame: frame,
                                                               viewController: self,
                                                               alertContainer: self.bottomContentStackView)
            case .deviceOwnerFailed:
                break // Keep showing bvc
            case .passCodeRequired:
                self.navigationHandler?.showRequiredPassCode()
            }
        }
    }

    func showCreditCardAutofillSheet(fieldValues: UnencryptedCreditCardFields) {
        self.profile.autofill.checkForCreditCardExistance(
            cardNumber: fieldValues.ccNumberLast4
        ) { existingCard, error in
            guard let existingCard = existingCard else {
                DispatchQueue.main.async {
                    self.navigationHandler?.showCreditCardAutofill(creditCard: nil,
                                                                   decryptedCard: fieldValues,
                                                                   viewType: .save,
                                                                   frame: nil,
                                                                   viewController: self,
                                                                   alertContainer: self.bottomContentStackView)
                }
                return
            }

            // card already saved should update if any of its other values are different
            if !fieldValues.isEqualToCreditCard(creditCard: existingCard) {
                DispatchQueue.main.async {
                    self.navigationHandler?.showCreditCardAutofill(creditCard: existingCard,
                                                                   decryptedCard: fieldValues,
                                                                   viewType: .update,
                                                                   frame: nil,
                                                                   viewController: self,
                                                                   alertContainer: self.bottomContentStackView)
                }
            }
        }
    }

    // MARK: Overlay View
    // Disable search suggests view only if user is in private mode and setting is enabled
    private var shouldDisableSearchSuggestsForPrivateMode: Bool {
        let alwaysShowSearchSuggestionsView = browserViewControllerLens?
            .browserViewControllerState
            .searchScreenState
            .showSearchSugestionsView ?? false

        let isSettingEnabled = searchEnginesManager.shouldShowPrivateModeSearchSuggestions

        return !alwaysShowSearchSuggestionsView && !isSettingEnabled
    }

    // Configure dimming view to show for private mode
    private func configureDimmingView() {
        if let selectedTab = tabManager.selectedTab, selectedTab.isPrivate {
            view.addSubview(privateModeDimmingView)
            view.bringSubviewToFront(privateModeDimmingView)

            NSLayoutConstraint.activate([
                privateModeDimmingView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
                privateModeDimmingView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
                privateModeDimmingView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
                privateModeDimmingView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor)
            ])
        }
    }

    // Determines the view user should see when editing the url bar
    // Dimming view appears if private mode search suggest is disabled
    // Otherwise shows search suggests screen
    func configureOverlayView() {
        if shouldDisableSearchSuggestsForPrivateMode {
            configureDimmingView()
        } else {
            showSearchController()
        }
    }

    // MARK: Page Zoom

    func handlePageZoomSettingsChanged() {
        zoomManager.updateZoomChangedInOtherWindow()
        zoomPageBar?.updateZoomLabel(zoomValue: zoomManager.getZoomLevel())
    }

    func handlePageZoomLevelUpdated(notificationWindowUUID: WindowUUID?, zoomSetting: DomainZoomLevel?) {
        guard let notificationWindowUUID,
              let zoomSetting,
              notificationWindowUUID != windowUUID else { return }
        updateForZoomChangedInOtherIPadWindow(zoom: zoomSetting)
    }

    // MARK: Themeable

    func currentTheme() -> Theme {
        return themeManager.getCurrentTheme(for: windowUUID)
    }

    func applyTheme() {
        let currentTheme = currentTheme()
        statusBarOverlay.hasTopTabs = toolbarHelper.shouldShowTabStrip(for: traitCollection)
        statusBarOverlay.applyTheme(theme: currentTheme)

        // to make sure on homepage with bottom search bar the status bar is hidden
        // we have to adjust the background color to match the homepage background color
        let isBottomSearchHomepage = isBottomSearchBar && tabManager.selectedTab?.isFxHomeTab ?? false
        let colors = currentTheme.colors
        backgroundView.backgroundColor = isBottomSearchHomepage ? colors.layer1 : colors.layerSurfaceLow
        updateVerticalBarBackground()
        if #available(iOS 26, *), let glassEffect = effect as? UIGlassEffect {
            glassEffect.tintColor = currentTheme.colors.layerToolbarGlass.withAlphaComponent(0.5)
            bottomBlurView.effect = glassEffect
            topBlurView.effect = glassEffect
        }

        setNeedsStatusBarAppearanceUpdate()

        tabManager.selectedTab?.applyTheme(theme: currentTheme)

        let isPrivate = tabManager.selectedTab?.isPrivate ?? false
        addressToolbarContainer.applyUIMode(isPrivate: isPrivate, theme: currentTheme)
        documentLoadingView?.applyTheme(theme: currentTheme)
        quickAnswersReturnPillPresenter?.applyTheme(currentTheme)
        vpnStatusPillPresenter.applyTheme(currentTheme)

        guard let contentScript = tabManager.selectedTab?.getContentScript(name: ReaderMode.name()) else { return }
        applyThemeForPreferences(profile.prefs, contentScript: contentScript)
    }

    private func updateVerticalBarBackground() {
        let useVerticalBarBackground = shouldUseVerticalBarBackground
        verticalBarBackgroundView.isHidden = !useVerticalBarBackground

        guard useVerticalBarBackground,
              contentContainer.hasWebView,
              let webView = tabManager.selectedTab?.webView else {
            verticalBarBackgroundObservation?.invalidate()
            verticalBarBackgroundObservation = nil
            observedVerticalBarWebView = nil
            if verticalBarBackgroundView.backgroundColor != nil {
                verticalBarBackgroundView.backgroundColor = nil
            }
            return
        }

        guard observedVerticalBarWebView !== webView else { return }
        verticalBarBackgroundObservation?.invalidate()
        observedVerticalBarWebView = webView
        verticalBarBackgroundObservation = webView.observe(
            \.underPageBackgroundColor, options: [.initial, .new]
        ) { [weak self] webView, _ in
            ensureMainThread {
                // A queued color update may arrive after switching tabs or showing native content.
                guard let self,
                      self.observedVerticalBarWebView === webView,
                      self.contentContainer.hasWebView,
                      self.tabManager.selectedTab?.webView === webView else { return }
                let color = webView.underPageBackgroundColor
                guard self.verticalBarBackgroundView.backgroundColor != color else { return }
                self.verticalBarBackgroundView.backgroundColor = color
            }
        }
    }

    // MARK: - Telemetry

    private func logTelemetryForAppDidEnterBackground() {
        SearchBarSettingsViewModel.recordLocationTelemetry(for: isBottomSearchBar ? .bottom : .top)

        if UIDevice.current.userInterfaceIdiom == .pad {
            let windowManager: WindowManager = AppContainer.shared.resolve()
            let windowCountExtras = [
                TelemetryWrapper.EventExtraKey.windowCount.rawValue: UInt64(windowManager.windows.count)
            ]
            TelemetryWrapper.recordEvent(category: .information,
                                         method: .background,
                                         object: .iPadWindowCount,
                                         extras: windowCountExtras)
        }
    }

    // MARK: - LibraryPanelDelegate

    func libraryPanel(didSelectURL url: URL, visitType: VisitType) {
        guard let tab = tabManager.selectedTab else { return }

        // Handle keyboard shortcuts from homepage with url selection
        // (ex: Cmd + Tap on Link; which is a cell in this case)
        if navigateLinkShortcutIfNeeded(url: url) {
            return
        }
        finishEditingAndSubmit(url, visitType: visitType, forTab: tab)
    }

    func libraryPanelDidRequestToOpenInNewTab(_ url: URL, isPrivate: Bool) {
        let tab = self.tabManager.addTab(
            URLRequest(url: url),
            afterTab: self.tabManager.selectedTab,
            isPrivate: isPrivate
        )
        // If we are showing top tabs a user can just use the top tab bar
        // If in overlay mode switching doesn't correctly dismiss the home panels
        guard !topTabsVisible, !addressToolbarContainer.inOverlayMode else { return }
        // We're not showing the top tabs; show a toast to quick switch to the fresh new tab.
        let viewModel = ButtonToastViewModel(labelText: .ContextMenuButtonToastNewTabOpenedLabelText,
                                             buttonText: .ContextMenuButtonToastNewTabOpenedButtonText)
        let toast = ButtonToast(viewModel: viewModel,
                                theme: currentTheme(),
                                completion: { buttonPressed in
            if buttonPressed {
                self.tabManager.selectTab(tab)
            }
        })
        self.show(toast: toast)
    }

    var libraryPanelWindowUUID: WindowUUID {
        return windowUUID
    }

    // MARK: - RecentlyClosedPanelDelegate

    func openRecentlyClosedSiteInNewTab(_ url: URL, isPrivate: Bool) {
        tabManager.selectTab(tabManager.addTab(URLRequest(url: url)))
    }

    // MARK: - BrowserFrameInfoProvider

    func getHeaderSize() -> CGSize {
        return header.frame.size
    }

    func getBottomContainerSize() -> CGSize {
        return bottomContainer.frame.size
    }

    func getOverKeyboardContainerSize() -> CGSize {
        return overKeyboardContainer.frame.size
    }

    // MARK: - AddressToolbarContainerDelegate
    func searchSuggestions(searchTerm: String) {
        openSuggestions(searchTerm: searchTerm)
        searchLoader?.query = searchTerm
    }

    func openBrowser(searchTerm: String) {
        didSubmitSearchText(searchTerm)
    }

    func addressToolbarDidHideEditingAccessoryButton() {
        dismissGoogleLensTip()
    }

    func openSuggestions(searchTerm: String) {
        if searchTerm.isEmpty {
            showZeroSearchView()
        } else {
            configureOverlayView()
        }
        searchController?.viewModel.searchQuery = searchTerm
        searchController?.searchTelemetry?.searchQuery = searchTerm
        searchController?.searchTelemetry?.clearVisibleResults()
        searchController?.searchTelemetry?.determineInteractionType()
    }

    /// Zero search describes the state in which the user highlights the address bar, but no
    /// text has been entered.
    /// We only want to display if webview, user has either trending searches or recent searches enabled
    /// and is not private mode.
    private func showZeroSearchView() {
        let isPrivateTab = tabManager.selectedTab?.isPrivate ?? false
        guard contentContainer.hasWebView, isRecentOrTrendingSearchEnabled, !isPrivateTab else {
            hideSearchController()
            return
        }
        showSearchController()
    }

    // Also implements
    // NavigationToolbarContainerDelegate::configureContextualHint(for button: UIButton, with contextualHintType: String)
    func configureContextualHint(for button: UIButton, with contextualHintType: String) {
        switch contextualHintType {
        case ContextualHintType.navigation.rawValue:
            configureNavigationContextualHint(button)
        case ContextualHintType.summarizeToolbarEntry.rawValue:
            configureSummarizeToolbarEntryContextualHint(for: button)
        case TipKitHintType.googleLens.rawValue:
            configureGoogleLensTip(for: button)
        default:
            return
        }
    }

    func addressToolbarDidBeginEditing(searchTerm: String, shouldShowSuggestions: Bool) {
        addressToolbarDidEnterOverlayMode(addressToolbarContainer)
    }

    func addressToolbarContainerAccessibilityActions() -> [UIAccessibilityCustomAction]? {
        if UIPasteboard.general.hasStrings {
            return [pasteGoAction, pasteAction, copyAddressAction].compactMap { $0?.accessibilityCustomAction }
        } else {
            return [copyAddressAction].compactMap { $0?.accessibilityCustomAction }
        }
    }

    func addressToolbarDidEnterOverlayMode(_ view: UIView) {
        quickAnswersReturnPillPresenter?.updateVisibility()
        vpnStatusPillPresenter.hide(animated: true)
        guard let profile = profile as? BrowserProfile else { return }

        if isSwipingTabsEnabled {
            tabSwipeGestureHandler?.disablePanGestureRecognizer()
            addressToolbarContainer.hideSkeletonBars()
        }

        if .blankPage == NewTabAccessors.getNewTabPage(profile.prefs) {
            UIAccessibility.post(
                notification: UIAccessibility.Notification.screenChanged,
                argument: UIAccessibility.Notification.screenChanged
            )
        } else {
            if let toast = clipboardBarDisplayHandler?.clipboardToast {
                toast.removeFromSuperview()
            }
            // Instead of showing homepage when user enters overlay mode,
            // we want to show the zero search state if trending searches or recent searches is enabled or if in private mode
            // we handle that in `showZeroSearchView()` and avoid embedding homepage here.
            let isPrivateMode = tabManager.selectedTab?.isPrivate ?? false
            if !isRecentOrTrendingSearchEnabled || isPrivateMode {
                deferOverlayContentPresentation { $0.showEmbeddedHomepage(inline: false, isPrivate: isPrivateMode) }
            }
        }

        (view as? ThemeApplicable)?.applyTheme(theme: currentTheme())
    }

    func addressToolbar(_ view: UIView, didLeaveOverlayModeForReason reason: URLBarLeaveOverlayModeReason) {
        quickAnswersReturnPillPresenter?.updateVisibility()
        if isSwipingTabsEnabled {
            let showNavToolbar = toolbarHelper.shouldShowNavigationToolbar(for: traitCollection)
            if showNavToolbar {
                tabSwipeGestureHandler?.enablePanGestureRecognizer()
            }
        }
        if searchSessionState == .active {
            // This delegate method may be called even if the user isn't
            // currently searching, but we only want to update the search
            // session state if they are.
            searchSessionState = switch reason {
            case .finished: .engaged
            case .cancelled: .abandoned
            }
        }
        destroySearchController()
        pendingSearchAccessPoint = nil
        updateInContentHomePanel(tabManager.selectedTab?.url as URL?)

        (view as? ThemeApplicable)?.applyTheme(theme: currentTheme())
    }

    func addressToolbarDidBeginDragInteraction() {
        dismissVisibleMenus()
    }

    func addressToolbarDidTapSearchEngine(_ searchEngineView: UIView) {
        navigationHandler?.showSearchEngineSelection(forSourceView: searchEngineView)
    }

    // MARK: - Relay Additions

    private func handleEmailFieldDetected(for tab: Tab?) {
        guard let tab, let tabURL = tab.url else { return }
        guard RelayController.isFeatureEnabled else { return }

        if relayController.emailFocusShouldDisplayRelayPrompt(url: tabURL) {
            relayController.telemetry.showPrompt()
            relayController.emailFieldFocused(in: tab)
            tab.webView?.accessoryView.useRelayMaskClosure = { [weak self] in self?.handleUseRelayMaskTapped() }
            tab.webView?.accessoryView.reloadViewFor(.relayEmailMask)
            Task { @MainActor [weak self] in
                guard let targetView = tab.webView?.accessoryView else { return }
                // For iPad, try to make the CFR point more precisely to the actual autofill button, since
                // the keyboards are significantly larger and the accessory is offset to the side of the screen.
                if UIDevice.current.userInterfaceIdiom == .pad,
                   let toolbarButton = targetView.toolbarItems.first(where: { $0 is AutofillAccessoryViewButtonItem }),
                   let buttonView = toolbarButton.customView {
                    self?.configureRelayContextualHint(for: buttonView)
                } else {
                    self?.configureRelayContextualHint(for: targetView)
                }
            }
        }
    }

    private func handleUseRelayMaskTapped() {
        guard RelayController.isFeatureEnabled else { return }
        guard let currentTab = tabManager.selectedTab else { return }
        relayController.populateEmailFieldWithRelayMask(for: currentTab) { [weak self] result in
            self?.handleRelayMaskResult(result)
        }
    }

    private func handleRelayMaskResult(_ result: RelayMaskGenerationResult) {
        let a11yAnnounce = String.RelayMask.RelayEmailMaskInsertedA11yAnnouncement
        switch result {
        case .newMaskGenerated:
            UIAccessibility.post(notification: .announcement, argument: a11yAnnounce)
        case .error, .expiredToken:
            let message = String.RelayMask.RelayEmailMaskGenericErrorMessage
            showPlainToast(message: message)
        case .freeTierLimitReached:
            UIAccessibility.post(notification: .announcement, argument: a11yAnnounce)
            let message = String.RelayMask.RelayEmailMaskFreeTierLimitReached
            showPlainToast(message: message)
        }
    }

    private func presentRelayContextualHint() {
        present(relayMaskContextHintVC, animated: true)
        UIAccessibility.post(notification: .layoutChanged, argument: relayMaskContextHintVC)
    }

    private func configureRelayContextualHint(for view: UIView) {
         relayMaskContextHintVC.configure(
             anchor: view,
             withArrowDirection: .down,
             andDelegate: self,
             presentedUsing: { [weak self] in
                 self?.presentRelayContextualHint()
             },
             andActionForButton: { },
             overlayState: overlayManager)
     }
}

extension BrowserViewController: LegacyClipboardBarDisplayHandlerDelegate {
    func shouldDisplay(clipBoardURL url: URL) {
        let viewModel = ButtonToastViewModel(
            labelText: .GoToCopiedLink,
            descriptionText: url.absoluteDisplayString,
            buttonText: .GoButtonTittle
        )

        let toast = ButtonToast(
            viewModel: viewModel,
            theme: currentTheme(),
            completion: { [weak self] buttonPressed in
                if buttonPressed {
                    let isPrivate = self?.tabManager.selectedTab?.isPrivate ?? false
                    self?.openURLInNewTab(url, isPrivate: isPrivate)
                }
            }
        )

        clipboardBarDisplayHandler?.clipboardToast = toast
        show(toast: toast, duration: LegacyClipboardBarDisplayHandler.UX.toastDelay)
    }
}

extension BrowserViewController: ClipboardBarDisplayHandlerDelegate {
    @available(iOS 16.0, *)
    func shouldDisplay() {
        let viewModel = ButtonToastViewModel(
            labelText: .GoToCopiedLink,
            buttonText: .GoButtonTittle
        )

        pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.url.identifier])

        let toast = PasteControlToast(
            viewModel: viewModel,
            theme: currentTheme(),
            target: self
        )

        clipboardBarDisplayHandler?.clipboardToast = toast
        show(toast: toast, duration: DefaultClipboardBarDisplayHandler.UX.toastDelay)
    }

    override func paste(itemProviders: [NSItemProvider]) {
        for provider in itemProviders where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            _ = provider.loadObject(ofClass: URL.self) { [weak self] url, _ in
                DispatchQueue.main.async {
                    let isPrivate = self?.tabManager.selectedTab?.isPrivate ?? false
                    self?.openURLInNewTab(url, isPrivate: isPrivate)
                }
            }
        }
    }
}

/**
 * History visit management.
 * TODO: this should be expanded to track various visit types; see Bug 1166084.
 */
extension BrowserViewController {
    func ignoreNavigationInTab(_ tab: Tab, navigation: WKNavigation) {
        self.ignoredNavigation.insert(navigation)
    }

    func recordNavigationInTab(_ tab: Tab, navigation: WKNavigation, visitType: VisitType) {
        self.typedNavigation[navigation] = visitType
    }

    /**
     * Untrack and do the right thing.
     */
    func getVisitTypeForTab(_ tab: Tab, navigation: WKNavigation?) -> VisitType? {
        guard let navigation = navigation else {
            // See https://github.com/WebKit/webkit/blob/master/Source/WebKit2/UIProcess/Cocoa/NavigationState.mm#L390
            return VisitType.link
        }

        if self.ignoredNavigation.remove(navigation) != nil {
            return nil
        }

        return self.typedNavigation.removeValue(forKey: navigation) ?? VisitType.link
    }
}

// MARK: - LegacyTabDelegate
extension BrowserViewController: LegacyTabDelegate {
    func tab(_ tab: Tab, didCreateWebView webView: WKWebView) {
        webView.frame = contentContainer.frame
        // Observers that live as long as the tab. Make sure these are all cleared in willDeleteWebView below!
        beginObserving(webView: webView)
        self.scrollController.beginObserving(scrollView: webView.scrollView)
        webView.uiDelegate = self

        let readerMode = ReaderMode(tab: tab)
        readerMode.delegate = self
        tab.addContentScript(readerMode, name: ReaderMode.name())

        let logins = LoginsHelper(
            tab: tab,
            profile: profile,
            theme: currentTheme()
        )
        tab.addContentScript(logins, name: LoginsHelper.name())
        logins.foundFieldValues = { [weak self, weak tab, weak webView] field, currentRequestId in
            Task {
                guard let tabURL = tab?.url else { return }

                // Handle email fields separately; currently only used for email masking (Relay service)
                guard field != .email else {
                    self?.handleEmailFieldDetected(for: tab)
                    return
                }

                let logins = (try? await self?.profile.logins.listLogins()) ?? []
                let loginsForCurrentTab = self?.filterLoginsForCurrentTab(logins: logins,
                                                                          tabURL: tabURL,
                                                                          field: field) ?? []
                if loginsForCurrentTab.isEmpty {
                    tab?.webView?.accessoryView.reloadViewFor(.standard)
                } else {
                    tab?.webView?.accessoryView.reloadViewFor(.login)
                    tab?.webView?.reloadInputViews()
                    TelemetryWrapper.recordEvent(
                        category: .action,
                        method: .view,
                        object: .loginsAutofillPromptShown
                    )
                }
                tab?.webView?.accessoryView.savedLoginsClosure = {
                    Task { @MainActor [weak self] in
                        // Dismiss keyboard
                        webView?.resignFirstResponder()
                        self?.authenticateSelectSavedLoginsClosureBottomSheet(
                            tabURL: tabURL,
                            currentRequestId: currentRequestId,
                            field: field
                        )
                    }
                }
            }
        }

        // Credit card autofill setup and callback
        autofillSetup(tab, didCreateWebView: webView)

        let contextMenuHelper = ContextMenuHelper(tab: tab)
        tab.addContentScript(contextMenuHelper, name: ContextMenuHelper.name())

        let errorHelper = ErrorPageHelper(certStore: profile.certStore)
        tab.addContentScript(errorHelper, name: ErrorPageHelper.name())

        let findInPageHelper = FindInPageHelper(tab: tab)
        findInPageHelper.delegate = self
        tab.addContentScript(findInPageHelper, name: FindInPageHelper.name())

        let adsHelper = AdsTelemetryHelper(tab: tab)
        tab.addContentScript(adsHelper, name: AdsTelemetryHelper.name())

        let translationsPageStateHelper = TranslationsPageStateHelper(tab: tab)
        tab.addContentScript(translationsPageStateHelper, name: TranslationsPageStateHelper.name())

        let noImageModeHelper = NoImageModeHelper(tab: tab)
        tab.addContentScript(noImageModeHelper, name: NoImageModeHelper.name())

        let downloadContentScript = DownloadContentScript(tab: tab)
        tab.addContentScript(downloadContentScript, name: DownloadContentScript.name())

        let printHelper = PrintHelper(tab: tab)
        tab.addContentScriptToPage(printHelper, name: PrintHelper.name())

        if DefaultWKEngineConfigurationProvider.isProxyEnabled {
            let proxyLeakGuardHelper = ProxyLeakGuardHelper()
            proxyLeakGuardHelper.onBlockedRequest = { [weak self, weak tab] api, _ in
                guard let self,
                      let tab,
                      tab === self.tabManager.selectedTab,
                      self.featureFlagsProvider.isEnabled(.vpnLeakGuardToast),
                      ProxyLeakGuardNoticeTracker.shared.shouldShowNotice()
                else { return }
                self.showProxyLeakGuardToast(isPrivate: tab.isPrivate, blockedAPI: api)
            }
            tab.addContentScriptToPage(proxyLeakGuardHelper, name: ProxyLeakGuardHelper.name())
        }

        let nightModeHelper = NightModeHelper()
        tab.addContentScriptToCustomWorld(nightModeHelper, name: NightModeHelper.name())

        // XXX: Bug 1390200 - Disable NSUserActivity/CoreSpotlight temporarily
        // let spotlightHelper = SpotlightHelper(tab: tab)
        // tab.addHelper(spotlightHelper, name: SpotlightHelper.name())

        tab.addContentScript(LocalRequestHelper(), name: LocalRequestHelper.name())

        let blocker = FirefoxTabContentBlocker(tab: tab, prefs: profile.prefs)
        tab.contentBlocker = blocker
        tab.addContentScript(blocker, name: FirefoxTabContentBlocker.name())

        tab.addContentScript(FocusHelper(tab: tab), name: FocusHelper.name())
    }

    private func filterLoginsForCurrentTab(logins: [Login],
                                           tabURL: URL,
                                           field: FocusFieldType) -> [Login] {
        return logins.filter { login in
            if field == FocusFieldType.username && login.username.isEmpty { return false }
            guard let recordHostnameURL = URL(string: login.hostname) else { return false }
            return recordHostnameURL.baseDomain == tabURL.baseDomain
        }
    }

    private func authenticateSelectSavedLoginsClosureBottomSheet(
        tabURL: URL,
        currentRequestId: String,
        field: FocusFieldType
    ) {
        appAuthenticator.getAuthenticationState { [unowned self] state in
            switch state {
            case .deviceOwnerAuthenticated:
                self.navigationHandler?.showSavedLoginAutofill(
                    tabURL: tabURL,
                    currentRequestId: currentRequestId,
                    field: field
                )
            case .deviceOwnerFailed:
                // Keep showing bvc
                break
            case .passCodeRequired:
                self.navigationHandler?.showRequiredPassCode()
            }
        }
    }

    func tab(_ tab: Tab, willDeleteWebView webView: WKWebView) {
        tab.cancelQueuedAlerts()
        stopObserving(webView: webView)
        scrollController.stopObserving(scrollView: webView.scrollView)
        webView.uiDelegate = nil
        webView.scrollView.delegate = nil
        webView.removeFromSuperview()
    }

    func tab(_ tab: Tab, didSelectFindInPageForSelection selection: String) {
        updateFindInPageVisibility(isVisible: true, withSearchText: selection)
        iOS15FindInPageBar?.text = selection
    }

    func tab(_ tab: Tab, didSelectSearchWithFirefoxForSelection selection: String) {
        openSearchNewTab(isPrivate: tab.isPrivate, selection, accessPoint: .context)
    }

    // MARK: - KVO Observation

    func beginObserving(webView: WKWebView) {
        guard !observedWebViews.contains(webView) else {
            logger.log("Duplicate observance of webView", level: .warning, category: .webview)
            return
        }
        observedWebViews.insert(webView)
        KVOs.forEach { webView.addObserver(self, forKeyPath: $0.rawValue, options: .new, context: nil) }
    }

    func stopObserving(webView: WKWebView) {
        guard observedWebViews.contains(webView) else {
            logger.log("Duplicate KVO de-registration of webView", level: .warning, category: .webview)
            return
        }
        observedWebViews.remove(webView)
        KVOs.forEach { webView.removeObserver(self, forKeyPath: $0.rawValue) }
    }

    /// Copy collection first to avoid mutation during iteration.
    func stopObservingAllWebViews() {
        let webViewsToCleanup = Array(observedWebViews)
        webViewsToCleanup.forEach { stopObserving(webView: $0) }
    }

    // MARK: Save Login Alert

    func tab(_ tab: Tab, didAddLoginAlert alert: SaveLoginAlert) {
        // If the Tab that had a SnackBar added to it is not currently
        // the selected Tab, do nothing right now. If/when the Tab gets
        // selected later, we will show the SnackBar at that time.
        guard tab == tabManager.selectedTab else { return }
        alert.applyTheme(theme: currentTheme())
        bottomContentStackView.addArrangedViewToBottom(alert, completion: {
            self.view.layoutIfNeeded()
        })
    }

    func tab(_ tab: Tab, didRemoveLoginAlert alert: SaveLoginAlert) {
        bottomContentStackView.removeArrangedView(alert)
    }
}

// MARK: HomePanelDelegate
// Those were methods initially created for the legacy homepage, but they need to stay since they are used
// nowadays in other use cases in our application (they were not just triggered from the legacy homepage).
extension BrowserViewController {
    func homePanel(didSelectURL url: URL, visitType: VisitType, isGoogleTopSite: Bool) {
        guard let tab = tabManager.selectedTab else { return }

        if isGoogleTopSite {
            tab.urlType = .googleTopSite
            searchTelemetry.shouldSetGoogleTopSiteSearch = true
        }

        // Handle keyboard shortcuts from homepage with url selection
        // (ex: Cmd + Tap on Link; which is a cell in this case)
        if navigateLinkShortcutIfNeeded(url: url) {
            return
        }

        finishEditingAndSubmit(url, visitType: visitType, forTab: tab)
    }

    func homePanelDidRequestToOpenInNewTab(_ url: URL, isPrivate: Bool, selectNewTab: Bool = false) {
        let tab = tabManager.addTab(URLRequest(url: url), afterTab: tabManager.selectedTab, isPrivate: isPrivate)
        // Select new tab automatically if needed
        guard !selectNewTab else {
            cancelEditMode()
            tabManager.selectTab(tab)
            return
        }

        // If we are showing toptabs a user can just use the top tab bar
        guard !topTabsVisible else { return }

        guard browserDelegate?.shouldShowNewTabToast(tab: tab) == true else { return }

        // We're not showing the top tabs; show a toast to quick switch to the fresh new tab.
        let viewModel = ButtonToastViewModel(labelText: .ContextMenuButtonToastNewTabOpenedLabelText,
                                             buttonText: .ContextMenuButtonToastNewTabOpenedButtonText)
        let toast = ButtonToast(viewModel: viewModel,
                                theme: currentTheme(),
                                completion: { buttonPressed in
            if buttonPressed {
                store.dispatch(ToolbarModernAction.cancelEdit(url: nil), forWindowUUID: self.windowUUID)
                self.tabManager.selectTab(tab)
            }
        })
        show(toast: toast)
    }

    func openRecentlyClosedTabs() {
        self.navigationHandler?.show(homepanelSection: .history)
        self.notificationCenter.post(name: .OpenRecentlyClosedTabs)
    }

    // MARK: - BrowserStatusBarScrollDelegate
    func homepageScrollViewDidScroll(scrollOffset: CGFloat) {
        updateToolbarDisplay(scrollOffset: scrollOffset)
    }
}

// MARK: - SearchViewController
extension BrowserViewController: SearchViewControllerDelegate {
    func searchViewController(
        _ searchViewController: SearchViewController,
        didSelectURL url: URL,
        searchTerm: String?
    ) {
        guard let tab = tabManager.selectedTab else { return }

        searchTelemetry.shouldSetUrlTypeSearch = true
        finishEditingAndSubmit(url, visitType: VisitType.typed, forTab: tab)
    }

    // In searchViewController when user selects an open tabs and switch to it
    func searchViewController(_ searchViewController: SearchViewController, uuid: String) {
        overlayManager.switchTab(shouldCancelLoading: true)
        if let tab = tabManager.getTabForUUID(uuid: uuid) {
            tabManager.selectTab(tab)
        }
    }

    func presentSearchSettingsController() {
        let searchSettingsTableViewController = SearchSettingsTableViewController(
            profile: profile,
            searchEnginesManager: searchEnginesManager,
            windowUUID: windowUUID,
            shouldUsePrivateOverride: false
        )
        let navController = ModalSettingsNavigationController(rootViewController: searchSettingsTableViewController)
        self.present(navController, animated: true, completion: nil)
    }

    func updateForDefaultSearchEngineDidChange() {
        // Update search icon when the search engine changes
        store.dispatch(SearchSettingsModernAction.searchEngineDidChange, forWindowUUID: windowUUID)
        searchController?.reloadSearchEngines()
        searchController?.reloadData()
    }

    func searchEnginesDidUpdate() {
        updateForDefaultSearchEngineDidChange()

        // Engines load async, so refresh top sites to rebuild the
        // Google top site with the loaded engine partner codes.
        let windowManager: WindowManager = AppContainer.shared.resolve()
        for windowUUID in windowManager.windows.keys {
            store.dispatch(
                HomepageAction(
                    windowUUID: windowUUID,
                    actionType: HomepageMiddlewareActionType.topSitesUpdated
                )
            )
        }
    }

    func setLocationView(text: String, search: Bool) {
        store.dispatch(ToolbarModernAction.searchTermDidSet(searchTerm: text), forWindowUUID: windowUUID)

        if search {
            openSuggestions(searchTerm: text)
            searchLoader?.setQueryWithoutAutocomplete(text)
        }
    }

    func searchViewController(
        _ searchViewController: SearchViewController,
        didHighlightText text: String,
        search: Bool
    ) {
        searchViewController.searchTelemetry?.interactionType = .refined
        setLocationView(text: text, search: search)
    }

    func searchViewController(_ searchViewController: SearchViewController, didAppend text: String) {
        searchViewController.searchTelemetry?.interactionType = .pasted
        setLocationView(text: text, search: false)
    }

    func searchViewControllerWillHide(_ searchViewController: SearchViewController) {
        let suggestTelemetry = FxSuggestTelemetry()

        switch searchSessionState {
        case .engaged:
            let visibleSuggestionsTelemetryInfo = searchViewController.visibleSuggestionsTelemetryInfo
            visibleSuggestionsTelemetryInfo.forEach {
                trackVisibleSuggestion(telemetryInfo: $0, suggestTelemetry: suggestTelemetry)
            }
            searchViewController.searchTelemetry?.recordURLBarSearchEngagementTelemetryEvent()
        case .abandoned:
            searchViewController.searchTelemetry?.engagementType = .dismiss
            let visibleSuggestionsTelemetryInfo = searchViewController.visibleSuggestionsTelemetryInfo
            visibleSuggestionsTelemetryInfo.forEach {
                trackVisibleSuggestion(telemetryInfo: $0, suggestTelemetry: suggestTelemetry)
            }
            searchViewController.searchTelemetry?.recordURLBarSearchAbandonmentTelemetryEvent()
        default:
            break
        }
    }

    /// Records telemetry for a suggestion that was visible during an engaged or
    /// abandoned search session. The user may have tapped on this suggestion
    /// or on a different suggestion, typed in a search term or a URL, or
    /// dismissed the URL bar without completing their search.
    func trackVisibleSuggestion(telemetryInfo info: SearchViewVisibleSuggestionTelemetryInfo,
                                suggestTelemetry: FxSuggestTelemetry) {
        switch info {
        // A sponsored or non-sponsored suggestion from Firefox Suggest.
        case let .firefoxSuggestion(telemetryInfo, position, didTap):
            let didAbandonSearchSession = searchSessionState == .abandoned
            suggestTelemetry.impressionEvent(telemetryInfo: telemetryInfo,
                                             position: position,
                                             didTap: didTap,
                                             didAbandonSearchSession: didAbandonSearchSession)

            if didTap {
                suggestTelemetry.clickEvent(telemetryInfo: telemetryInfo,
                                            position: position)
            }
        }
    }
}

extension BrowserViewController: TabManagerDelegate {
    func tabManager(_ tabManager: TabManager, didSelectedTabChange selectedTab: Tab, previousTab: Tab?, isRestoring: Bool) {
        // Failing to have a non-nil webView by this point will cause the toolbar scrolling behaviour to regress,
        // back/forward buttons never to become enabled, etc. on tab restore after launch. [FXIOS-9785, FXIOS-9781]
        assert(selectedTab.webView != nil, "Setup will fail if the webView is not initialized for selectedTab")

        // Remove the old accessibilityLabel only when the selected tab isn't the previous tab.
        // When the previous webview isn't visible anymore we ensure proper clean up for tests.
        if let previousWebView = previousTab?.webView, selectedTab != previousTab {
            previousWebView.endEditing(true)
            previousWebView.accessibilityLabel = nil
            previousWebView.accessibilityElementsHidden = true
            previousWebView.accessibilityIdentifier = nil
            previousWebView.removeFromSuperview()
        }

        var needsReload = false
        if let webView = selectedTab.webView {
            webView.accessibilityLabel = .WebViewAccessibilityLabel
            webView.accessibilityIdentifier = AccessibilityIdentifiers.Browser.WebView.contentView
            webView.accessibilityElementsHidden = false

            updateSelectedTabWebview(selectedTab: selectedTab, previousTab: previousTab, webView: webView)

            // Do not reload if it's an about:blank page [FXIOS-14782]
            if webView.url == nil && selectedTab.url?.absoluteString != "about:blank" {
                logger.log("Webview was zombified, reloading tab upon selection", level: .debug, category: .lifecycle)
                // [FXIOS-15440] Blank page when opening inactive tabs from tab tray
                // The URL is nil when this happens so we reload that tab upon selection
                needsReload = true
            }
        }

        updateUIAfterTabSelection(selectedTab: selectedTab, previousTab: previousTab)

        if needsReload {
            selectedTab.reload()
        }
    }

    private func updateSelectedTabWebview(selectedTab: Tab, previousTab: Tab?, webView: TabWebView) {
        if selectedTab.isFxHomeTab && previousTab != nil {
            store.dispatch(
                GeneralBrowserAction(
                    windowUUID: windowUUID,
                    actionType: GeneralBrowserActionType.didSelectedTabChangeToHomepage
                )
            )
        } else if let url = webView.url, InternalURL(url)?.isErrorPage == true {
            updateInContentHomePanel(url)
        }
    }

    // Selecting a new tab triggers a lot of UI updates, with some of them being to ensure the content
    // shown is the right one for that particular tab content.
    private func updateUIAfterTabSelection(selectedTab: Tab, previousTab: Tab?) {
        // Ensure tab PDF content is up-to-date
        if selectedTab.isDownloadingDocument() {
            navigationHandler?.showDocumentLoading()
        } else {
            navigationHandler?.removeDocumentLoading()
        }

        // Update theme upon tab selection
        if previousTab == nil || selectedTab.isPrivate != previousTab?.isPrivate {
            applyTheme()

            // TODO: [FXIOS-8907] Ideally we shouldn't create tabs as a side-effect of UI theme updates.
            var ui = [PrivateModeUI?]()
            ui = [topTabsViewController]
            ui.forEach { $0?.applyUIMode(isPrivate: selectedTab.isPrivate, theme: currentTheme()) }
        } else {
            // Theme is applied to the tab and webView in the else case
            // because in the if block is applied already to all the tabs and web views
            selectedTab.applyTheme(theme: currentTheme())
            selectedTab.webView?.applyTheme(theme: currentTheme())
        }

        updateURLBarDisplayURL(selectedTab)
        if addressToolbarContainer.inOverlayMode, selectedTab.url?.displayURL != nil {
            addressToolbarContainer.leaveOverlayMode(reason: .finished, shouldCancelLoading: false)
        }

        if let privateModeButton = topTabsViewController?.privateModeButton,
           previousTab != nil && previousTab?.isPrivate != selectedTab.isPrivate {
            privateModeButton.setSelected(selectedTab.isPrivate, animated: true)
        }
        readerModeCache = selectedTab.isPrivate ? MemoryReaderModeCache.shared : DiskReaderModeCache.shared
        ReaderModeHandlers.setCache(readerModeCache)

        if let scrollController = scrollController as? LegacyTabScrollProvider {
            scrollController.tab = selectedTab
        } else {
            scrollController.tabProvider = TabProviderAdapter(selectedTab)
        }

        updateTabCountUsingTabManager(tabManager)

        bottomContentStackView.removeAllArrangedViews()

        if let alert = selectedTab.loginAlert {
            bottomContentStackView.addArrangedViewToBottom(alert, completion: { self.view.layoutIfNeeded() })
        }

        updateFindInPageVisibility(isVisible: false, tab: previousTab)
        dispatchBackForwardToolbarAction(canGoBack: selectedTab.canGoBack,
                                         canGoForward: selectedTab.canGoForward,
                                         windowUUID: windowUUID)

        restoreProgressBar(for: selectedTab)

        // When the newly selected tab is the homepage or another internal tab,
        // we need to explicitly set the reader mode state to be unavailable.
        if let url = selectedTab.webView?.url, InternalURL.scheme != url.scheme,
           let readerMode = selectedTab.getContentScript(name: ReaderMode.name()) as? ReaderMode {
            updateReaderModeState(for: selectedTab, readerModeState: readerMode.state)
            if isShowingReaderMode(tab: selectedTab) {
                showReaderModeBar(animated: false)
            } else {
                hideReaderModeBar(animated: false)
            }
        } else {
            updateReaderModeState(for: selectedTab, readerModeState: .unavailable)
        }

        if topTabsVisible {
            /// If we are on iPad we need to trigger `willNavigateAway` when switching tabs
            willNavigateAway(from: previousTab)
            topTabsDidChangeTab()
        } else if isSwipingTabsEnabled {
            addressToolbarContainer.updateSkeletonAddressBarsVisibility(tabManager: tabManager)
        }
    }

    // Restores the progress bar state for the newly selected tab.
    // Shows the bar at the tab's current load progress if it is still loading a real URL,
    // otherwise hides it.
    private func restoreProgressBar(for tab: Tab) {
        guard let webView = tab.webView else {
            addressToolbarContainer.hideProgressBar()
            return
        }

        let isInternalURL = webView.url.map { InternalURL.isValid(url: $0) } ?? true
        if !isInternalURL && webView.isLoading {
            addressToolbarContainer.updateProgressBar(progress: webView.estimatedProgress)
        } else {
            addressToolbarContainer.hideProgressBar()
        }
    }

    func tabManager(_ tabManager: TabManager, didAddTab tab: Tab, placeNextToParentTab: Bool, isRestoring: Bool) {
        // If we are restoring tabs then we update the count once at the end
        if !isRestoring {
            updateTabCountUsingTabManager(tabManager)
        }
        tab.tabDelegate = self

        // Show the Toolbar if a link from the current tab, open another tab
        if placeNextToParentTab {
            scrollController.showToolbars(animated: false)
        }
    }

    func tabManager(_ tabManager: TabManager, didRemoveTab tab: Tab, isRestoring: Bool) {
        if let url = tab.lastKnownUrl, !(InternalURL(url)?.isAboutURL ?? false), !tab.isPrivate {
            profile.recentlyClosedTabs.addTab(url as URL,
                                              title: tab.lastTitle,
                                              lastExecutedTime: tab.lastExecutedTime)
        }
        addressToolbarContainer.updateProgressBar(progress: 0)
        updateTabCountUsingTabManager(tabManager)
    }

    func tabManagerDidAddTabs(_ tabManager: TabManager) {
        updateTabCountUsingTabManager(tabManager)
    }

    func tabManagerDidRestoreTabs(_ tabManager: TabManager) {
        // The deeplink-optimization restore path no longer fires `TabManagerDelegate.didAddTab` per restored tab,
        // so `tab.tabDelegate` is never assigned during restoration otherwise.
        if isDeeplinkOptimizationRefactorEnabled {
            for tab in tabManager.tabs {
                tab.tabDelegate = self
            }
        }
        updateTabCountUsingTabManager(tabManager)
    }

    private func showProxyLeakGuardToast(isPrivate: Bool, blockedAPI: ProxyLeakGuardHelper.BlockedAPI) {
        let viewModel = ButtonToastViewModel(labelText: .VPN.ProxyLeakGuard.BlockedContentToast,
                                             buttonText: .VPN.ProxyLeakGuard.LearnMoreButton)
        let toast = ButtonToast(viewModel: viewModel,
                                theme: currentTheme(),
                                completion: { [weak self] buttonPressed in
            guard buttonPressed else { return }
            self?.openURLInNewTab(ProxyLeakGuardHelper.learnMoreURL, isPrivate: isPrivate)
        })
        show(toast: toast)
        vpnTelemetry.recordLeakGuardToastShown(blockedAPI: VPNLeakGuardBlockedAPI(blockedAPI))
    }

    func showPlainToast(message: String) {
        let viewModel = PlainToastViewModel(labelText: message)
        let toast = PlainToast(viewModel: viewModel, theme: currentTheme(), completion: nil)
        show(toast: toast)
    }

    func show(toast: Toast,
              afterWaiting delay: DispatchTimeInterval = Toast.UX.toastDelayBefore,
              duration: DispatchTimeInterval? = Toast.UX.toastDismissAfter) {
        if let downloadToast = toast as? DownloadToast {
            self.downloadToast = downloadToast
        }

        // If BVC isn't visible hold on to this toast until viewDidAppear
        if self.view.window == nil {
            self.pendingToast = toast
            return
        }

        toast.onPresentationChange = { [weak self] in
            self?.quickAnswersReturnPillPresenter?.updateVisibility()
        }

        scrollController.showToolbars(animated: false)
        toast.showToast(viewController: self, delay: delay, duration: duration) { toast in
            [
                toast.leadingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.leadingAnchor,
                                               constant: Toast.UX.toastSidePadding),
                toast.trailingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.trailingAnchor,
                                                constant: -Toast.UX.toastSidePadding),
                toast.bottomAnchor.constraint(equalTo: self.bottomContentStackView.bottomAnchor)
            ]
        }
    }

    func tabManagerDidRemoveAllTabs(_ tabManager: TabManager, toast: ButtonToast?) {
        guard let toast = toast, !(tabManager.selectedTab?.isPrivate ?? false) else { return }
        // The toast is created from TabManager which doesn't have access to themeManager
        // The whole toast system needs some rework so as compromised solution before the rework I create the toast
        // with light theme and force apply theme with real theme before showing
        toast.applyTheme(theme: currentTheme())
        show(toast: toast, afterWaiting: ButtonToast.UX.delay)
    }

    func updateTabCountUsingTabManager(_ tabManager: TabManager, animated: Bool = true) {
        if tabManager.selectedTab != nil {
            updateToolbarTabCount(tabManager.tabsInCurrentGroup.count)
        }
        updateTabGroupsToolbarButton(TabGroupsToolbarButtonConfiguration(tabManager: tabManager))
    }

    func tabManagerUpdateCount() {
        updateTabCountUsingTabManager(self.tabManager)
    }

    private func updateToolbarTabCount(_ count: Int) {
        // Only dispatch action when the number of tabs is different from what is saved in the state
        // to avoid having the toolbar re-displayed
        guard let toolbarState = store.state.componentState(ToolbarState.self, for: .toolbar, window: windowUUID),
              toolbarState.numberOfTabs != count
        else { return }

        store.dispatch(ToolbarModernAction.numberOfTabsChanged(count: count), forWindowUUID: windowUUID)
    }

    private func updateTabGroupsToolbarButton(_ configuration: TabGroupsToolbarButtonConfiguration?) {
        guard let toolbarState = store.state.componentState(ToolbarState.self, for: .toolbar, window: windowUUID),
              toolbarState.tabGroupsButton != configuration
        else { return }

        store.dispatch(ToolbarModernAction.tabGroupsButtonChanged(configuration: configuration),
                       forWindowUUID: windowUUID)
    }
}

// MARK: - UIPopoverPresentationControllerDelegate

extension BrowserViewController: UIPopoverPresentationControllerDelegate {
    func popoverPresentationControllerDidDismissPopover(
        _ popoverPresentationController: UIPopoverPresentationController
    ) {
        displayedPopoverController = nil
    }
}

extension BrowserViewController: UIAdaptivePresentationControllerDelegate {
    // Returning None here makes sure that the Popover is actually presented as a Popover and
    // not as a full-screen modal, which is the default on compact device classes.
    func adaptivePresentationStyle(
        for controller: UIPresentationController,
        traitCollection: UITraitCollection
    ) -> UIModalPresentationStyle {
        return .none
    }
}

extension BrowserViewController {
    /// Used to get the context menu save image in the context menu, shown from long press on webview links
    func getImageData(_ url: URL, success: @escaping @MainActor @Sendable (Data) -> Void) {
        getImageData(url, success: success, failure: {})
    }

    func getImageData(_ url: URL,
                      success: @escaping @MainActor @Sendable (Data) -> Void,
                      failure: @escaping @MainActor @Sendable () -> Void) {
        makeURLSession(
            userAgent: UserAgent.fxaUserAgent,
            configuration: URLSessionConfiguration.defaultMPTCP.withVPNProxy()).dataTask(with: url
            ) { (data, response, error) in
            if validatedHTTPResponse(response, statusCode: 200..<300) != nil,
               let data = data {
                ensureMainThread {
                    success(data)
                }
            } else {
                ensureMainThread {
                    failure()
                }
            }
        }.resume()
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        keyboardPressesHandler().handlePressesBegan(presses, with: event)
        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        keyboardPressesHandler().handlePressesEnded(presses, with: event)
        super.pressesEnded(presses, with: event)
    }
}

extension BrowserViewController {
    // no-op - relates to UIImageWriteToSavedPhotosAlbum
    @objc
    func image(_ image: UIImage, didFinishSavingWithError error: NSError?, contextInfo: UnsafeRawPointer) { }
}

extension BrowserViewController: KeyboardHelperDelegate {
    func keyboardHelper(_ keyboardHelper: KeyboardHelper, keyboardWillShowWithState state: KeyboardState) {
        updateKeyboardState(state)

        adjustBottomSearchBarForKeyboard()
        updateBottomContentStackViewConstraints()

        if isSwipingTabsEnabled {
            addressToolbarContainer.hideSkeletonBars()
        }

        UIView.animate(
            withDuration: state.animationDuration,
            delay: 0,
            options: [UIView.AnimationOptions(rawValue: UInt(state.animationCurve.rawValue << 16))],
            animations: {
                self.bottomContentStackView.layoutIfNeeded()
            })

        // When animation duration is zero the keyboard is already showing and we don't need
        // to update the toolbar again. This is the case when we are moving between fields in a form.
        if state.animationDuration > 0 {
            UIView.performWithoutAnimation {
                updateToolbarDisplay()
            }
        }
    }

    func keyboardHelper(_ keyboardHelper: KeyboardHelper, keyboardWillHideWithState state: KeyboardState) {
        // Clear accessory state at either toolbar position while preserving scroll-based collapse.
        if #available(iOS 26.0, *) {
            let action: ToolbarModernAction = scrollController.isToolbarFullyExpanded
                ? .keyboardDidHide
                : .accessoryViewVisibilityChanged(isVisible: false)
            store.dispatch(action, forWindowUUID: windowUUID)
        }
        updateKeyboardState(nil)
        adjustBottomSearchBarForKeyboard()
        updateBottomContentStackViewConstraints()

        UIView.animate(
            withDuration: state.animationDuration,
            delay: 0,
            options: [UIView.AnimationOptions(rawValue: UInt(state.animationCurve.rawValue << 16))],
            animations: {
                self.bottomContentStackView.layoutIfNeeded()
            })

        cancelEditingMode()
        // Avoid leaking the keyboard animation context into toolbar translucency updates. (FXIOS-14985)
        UIView.performWithoutAnimation {
            updateBlurViews()
            addOrUpdateMaskViewIfNeeded()
        }
    }

    func keyboardHelper(_ keyboardHelper: KeyboardHelper, keyboardDidHideWithState state: KeyboardState) {
        updateKeyboardState(nil)
        adjustBottomSearchBarForKeyboard()
        updateBottomContentStackViewConstraints()
        let toolbarState = store.state.componentState(ToolbarState.self, for: .toolbar, window: windowUUID)
        let isEditing = toolbarState?.addressToolbar.isEditing == true
        if !isEditing {
            store.dispatch(ToolbarModernAction.didKeyboardRequestChange(shouldShow: false), forWindowUUID: windowUUID)
        }
        tabManager.selectedTab?.setFindInPage(isBottomSearchBar: isBottomSearchBar,
                                              doesFindInPageBarExist: iOS15FindInPageBar != nil)
        guard isSwipingTabsEnabled else { return }
        tabSwipeGestureHandler?.enablePanGestureOnHomepageIfNeeded()
    }

    func keyboardHelper(_ keyboardHelper: KeyboardHelper, keyboardWillChangeWithState state: KeyboardState) {
        updateKeyboardState(state)
        // Keep the keyboard spacer and bottom constraints in sync as the keyboard frame changes
        // (e.g. accessory-view height changes, interactive scroll-to-dismiss). Without this the
        // spacer holds its previous height and leaves a gap below the address bar.
        adjustBottomSearchBarForKeyboard()
        updateBottomContentStackViewConstraints()
    }

    func keyboardHelper(_ keyboardHelper: KeyboardHelper, keyboardDidShowWithState state: KeyboardState) {
        updateKeyboardState(state)

        let toolbarState = store.state.componentState(ToolbarState.self, for: .toolbar, window: windowUUID)
        if toolbarState?.addressToolbar.isEditing == true {
            store.dispatch(ToolbarModernAction.didKeyboardRequestChange(shouldShow: true), forWindowUUID: windowUUID)
        }

        UIView.animate(
            withDuration: state.animationDuration,
            delay: 0,
            options: [UIView.AnimationOptions(rawValue: UInt(state.animationCurve.rawValue << 16))],
            animations: {
                self.bottomContentStackView.layoutIfNeeded()
            })
    }

    private func updateKeyboardState(_ state: KeyboardState?) {
        let wasKeyboardShowing = keyboardState != nil
        // Show and frame change notifications can describe a hidden keyboard (e.g. on rotation),
        // so only keep the state while the keyboard is actually on screen.
        keyboardState = state.flatMap { isKeyboardOnScreen($0) ? $0 : nil }
        guard (keyboardState != nil) != wasKeyboardShowing else { return }

        UIView.performWithoutAnimation {
            updateBlurViews()
        }
    }

    /// On iPhone the keyboard is always docked and spans the full width of the view. Frames sent while returning
    /// from the background can be rotated for the other orientation and overlap the view without any keyboard there.
    private func isKeyboardOnScreen(_ state: KeyboardState) -> Bool {
        let overlap = state.intersectionForView(view)
        guard overlap.size.height > 0 else { return false }
        guard UIDevice.current.userInterfaceIdiom != .pad else { return true }
        return overlap.size.width >= view.bounds.width - 1
    }

    private func cancelEditingMode() {
        // If keyboard is dismissed leave edit mode, Homepage case is handled in HomepageVC
        if isSwipingTabsEnabled {
            addressToolbarContainer.updateSkeletonAddressBarsVisibility(tabManager: tabManager)
        }
        guard shouldCancelEditing else { return }
        overlayManager.cancelEditing(shouldCancelLoading: false)
    }

    private var shouldCancelEditing: Bool {
        let newTabChoice = NewTabAccessors.getNewTabPage(profile.prefs)
        guard newTabChoice != .topSites, newTabChoice != .blankPage else { return false }

        let searchTerm = store.state.componentState(
            ToolbarState.self,
            for: .toolbar,
            window: windowUUID
        )?.addressToolbar.searchTerm

        return searchTerm == nil
    }
}

// MARK: JSPromptAlertControllerDelegate

extension BrowserViewController: JavascriptPromptAlertControllerDelegate {
    func promptAlertControllerDidDismiss(_ alertController: JavaScriptPromptAlertController) {
        logger.log("JS prompt was dismissed. Will dequeue next alert.",
                   level: .info,
                   category: .webview)

        checkForJSAlerts()
    }
}

extension BrowserViewController: TopTabsDelegate {
    func topTabsDidPressTabs() {
        // Technically is not changing tabs but is losing focus on urlbar
        overlayManager.switchTab(shouldCancelLoading: true)
    }

    func topTabsDidPressNewTab(_ isPrivate: Bool) {
        let shouldLoadCustomHomePage = newTabSettings == .homePage
        let homePageURL = NewTabHomePageAccessors.getHomePage(profile.prefs)

        if shouldLoadCustomHomePage, let url = homePageURL {
            openBlankNewTab(focusLocationField: false, isPrivate: isPrivate)
            tabManager.selectedTab?.loadRequest(PrivilegedRequest(url: url) as URLRequest)
        } else {
            openBlankNewTab(focusLocationField: true, isPrivate: isPrivate)
            overlayManager.openNewTab(url: nil, newTabSettings: newTabSettings)
        }
    }

    func topTabsNewTabMenu() -> UIMenu? {
        return makeNewTabMenu()
    }

    func topTabsDidChangeTab() {
        // Only for iPad leave overlay mode on tab change
        overlayManager.switchTab(shouldCancelLoading: true)
        updateZoomPageBarVisibility(visible: false)
        scrollController.didChangeTopTab()
    }

    func topTabsDidPressPrivateMode() {
        updateZoomPageBarVisibility(visible: false)
    }
}

extension BrowserViewController {
    func trackStartupTelemetry() async {
        let toolbarLocation: SearchBarPosition = self.isBottomSearchBar ? .bottom : .top
        SearchBarSettingsViewModel.recordLocationTelemetry(for: toolbarLocation)
        trackAccessibility()
        await trackNotificationPermission()
        appStartupTelemetry.sendStartupTelemetry()
        creditCardInitialSetupTelemetry()
    }

    func trackAccessibility() {
        typealias Key = TelemetryWrapper.EventExtraKey
        TelemetryWrapper.recordEvent(
            category: .action,
            method: .voiceOver,
            object: .app,
            extras: [Key.isVoiceOverRunning.rawValue: UIAccessibility.isVoiceOverRunning.description]
        )
        TelemetryWrapper.recordEvent(
            category: .action,
            method: .switchControl,
            object: .app,
            extras: [Key.isSwitchControlRunning.rawValue: UIAccessibility.isSwitchControlRunning.description]
        )
        TelemetryWrapper.recordEvent(
            category: .action,
            method: .reduceTransparency,
            object: .app,
            extras: [Key.isReduceTransparencyEnabled.rawValue: UIAccessibility.isReduceTransparencyEnabled.description]
        )
        TelemetryWrapper.recordEvent(
            category: .action,
            method: .reduceMotion,
            object: .app,
            extras: [Key.isReduceMotionEnabled.rawValue: UIAccessibility.isReduceMotionEnabled.description]
        )
        TelemetryWrapper.recordEvent(
            category: .action,
            method: .invertColors,
            object: .app,
            extras: [Key.isInvertColorsEnabled.rawValue: UIAccessibility.isInvertColorsEnabled.description]
        )

        ensureMainThread {
            let a11yEnabled = UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory.description
            let a11yCategory = UIApplication.shared.preferredContentSizeCategory.rawValue.description
            TelemetryWrapper.recordEvent(
                category: .action,
                method: .dynamicTextSize,
                object: .app,
                extras: [Key.isAccessibilitySizeEnabled.rawValue: a11yEnabled,
                         Key.preferredContentSizeCategory.rawValue: a11yCategory]
            )
        }
    }

    func trackNotificationPermission() async {
        _ = await NotificationManager().getNotificationSettings(sendTelemetry: true)
    }
}
