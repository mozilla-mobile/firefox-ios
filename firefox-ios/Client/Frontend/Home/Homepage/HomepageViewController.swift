// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common
import Redux
import Shared
import Storage
import ToolbarKit

final class HomepageViewController: UIViewController,
                                    UICollectionViewDelegate,
                                    UIGestureRecognizerDelegate,
                                    UIPopoverPresentationControllerDelegate,
                                    UIAdaptivePresentationControllerDelegate,
                                    ContentContainable,
                                    Screenshotable,
                                    Themeable,
                                    FeatureFlaggable,
                                    StoreSubscriber {
    // MARK: - Typealiases
    typealias SubscriberStateType = HomepageLens

    // MARK: - ContentContainable variables
    var contentType: ContentType = .homepage

    // MARK: - Themeable variables
    var themeManager: ThemeManager
    var themeListenerCancellable: Any?
    var notificationCenter: NotificationProtocol

    let windowUUID: WindowUUID
    var currentWindowUUID: UUID? { return windowUUID }
    weak var termsOfUseDelegate: TermsOfUseDelegate?

    // MARK: - Layout variables
    var statusBarFrame: CGRect? {
        guard let keyWindow = UIWindow.keyWindow else { return nil }

        return keyWindow.windowScene?.statusBarManager?.statusBarFrame
    }

    weak var statusBarScrollDelegate: StatusBarScrollDelegate?

    // MARK: - Private variables
    private typealias a11y = AccessibilityIdentifiers.FirefoxHomepage
    private var collectionView: UICollectionView?
    private var dataSource: HomepageDiffableDataSource?
    private lazy var sectionProvider = HomepageSectionLayoutProvider(windowUUID: windowUUID)
    // Tracks which tab the shared homepage instance is currently representing.
    private var activeTabUUID: TabUUID?

    private lazy var wallpaperView: WallpaperBackgroundView = .build { _ in }

    private let jumpBackInContextualHintViewController: ContextualHintViewController
    private let syncTabContextualHintViewController: ContextualHintViewController
    private var homepageLens: HomepageLens
    private var lastContentOffsetY: CGFloat = 0
    private var didFinishFirstLayout = false
    private var wallpaperTopConstraint: NSLayoutConstraint?
    private var wallpaperHeightConstraint: NSLayoutConstraint?
    private var centerSearchBarSnapshot: UIView?
    private var isCenterSearchBarMovingToTop = false
    lazy var embeddedAddressBarView: EmbeddedAddressBarView = .build { view in
        view.isHidden = true
        view.isUserInteractionEnabled = false
        view.layer.zPosition = 1
        view.accessibilityIdentifier = a11y.EmbeddedAddressBar.view
        view.clipsToBounds = true
    }
    private var isAnimatingEmbeddedAddressBarView = false
    private var embeddedAddressBarViewTopLayoutConstraint: NSLayoutConstraint?
    private var embeddedAddressBarViewTopCellConstraint: NSLayoutConstraint?
    private var collectionViewTopContentInset: CGFloat = 0

    private var currentHomepageTabState: HomepageTabState {
        guard let activeTabUUID else { return HomepageTabState() }
        return homepageTabStateStore.state(for: activeTabUUID)
    }

    private var currentTheme: Theme {
        themeManager.getCurrentTheme(for: windowUUID)
    }

    private var availableWidth: CGFloat {
        return view.frame.size.width
    }

    private lazy var nativeMenuHelper = HomeNativeMenuHelper(windowUUID: windowUUID, toastContainer: toastContainer)

    // MARK: - Private constants
    private let profile: Profile
    private let tabManager: TabManager
    private let homepageTabStateStore: HomepageTabStateStoring
    private let overlayManager: OverlayModeManager
    private let logger: Logger
    private let toastContainer: UIView

    // Telemetry related
    private var alreadyTrackedSections = Set<HomepageSection>()
    private var alreadyTrackedTopSites = Set<HomepageItem>()
    private let trackingImpressionsThrottler: MainThreadThrottlerProtocol

    // MARK: - Initializers
    init(windowUUID: WindowUUID,
         profile: Profile = AppContainer.shared.resolve(),
         themeManager: ThemeManager = AppContainer.shared.resolve(),
         tabManager: TabManager,
         homepageTabStateStore: HomepageTabStateStoring = HomepageTabStateStore(),
         overlayManager: OverlayModeManager,
         statusBarScrollDelegate: StatusBarScrollDelegate? = nil,
         toastContainer: UIView,
         notificationCenter: NotificationProtocol = NotificationCenter.default,
         logger: Logger = DefaultLogger.shared,
         throttler: MainThreadThrottlerProtocol = MainThreadThrottler(seconds: 0.5)
    ) {
        self.windowUUID = windowUUID
        self.themeManager = themeManager
        self.notificationCenter = notificationCenter
        self.profile = profile
        self.tabManager = tabManager
        self.homepageTabStateStore = homepageTabStateStore
        self.overlayManager = overlayManager
        self.statusBarScrollDelegate = statusBarScrollDelegate
        self.toastContainer = toastContainer
        self.logger = logger
        self.trackingImpressionsThrottler = throttler

        // FXIOS-11490: This should be refactored when we refactor CFR to adhere to Redux
        let jumpBackInContextualViewProvider = ContextualHintViewProvider(
            forHintType: .jumpBackIn,
            with: profile
        )
        self.jumpBackInContextualHintViewController = ContextualHintViewController(
            with: jumpBackInContextualViewProvider,
            windowUUID: windowUUID
        )

        let syncTabContextualViewProvider = ContextualHintViewProvider(
            forHintType: .jumpBackInSyncedTab,
            with: profile
        )
        self.syncTabContextualHintViewController = ContextualHintViewController(
            with: syncTabContextualViewProvider,
            windowUUID: windowUUID
        )

        homepageLens = HomepageLens(windowUUID: windowUUID)
        super.init(nibName: nil, bundle: nil)

        subscribeToRedux()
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
            unsubscribeFromRedux()
        }
    }

    func stopCFRsTimer() {
        jumpBackInContextualHintViewController.stopTimer()
        syncTabContextualHintViewController.stopTimer()
    }

    // MARK: - View lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        configureWallpaperView()
        configureCollectionView()
        setupLayout()
        configureDataSource()

        listenForThemeChanges(withNotificationCenter: notificationCenter)
        applyTheme()

        addTapGestureRecognizerToDismissKeyboard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        activeTabUUID = tabManager.selectedTab?.tabUUID
        refreshHomepageDataSourceSnapshot { [weak self] in
            self?.updateNewsHeaderPickerState()
        }

        /// Used as a trigger for showing a microsurvey based on viewing the homepage
        Experiments.events.recordEvent(BehavioralTargetingEvent.homepageViewed)
        store.dispatch(
            HomepageAction(
                windowUUID: windowUUID,
                actionType: HomepageActionType.viewWillAppear
            )
        )
        termsOfUseDelegate?.showTermsOfUse(context: .homepageOpened)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        store.dispatch(
            HomepageAction(
                windowUUID: windowUUID,
                actionType: HomepageActionType.viewDidAppear
            )
        )
        trackVisibleItemImpressions()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        store.dispatch(
            HomepageAction(
                windowUUID: windowUUID,
                actionType: HomepageActionType.viewWillDisappear
            )
        )
        stopCFRsTimer()
        saveVerticalScrollOffset()
        // Close an open context menu while its cell is still in the window, so the dismissal animation
        // doesn't target a view that is no longer in the hierarchy.
        collectionView?.contextMenuInteraction?.dismissMenu()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        resetTrackedObjects()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateWallpaperConstraints(
            availableWallpaperHeight: homepageLens.homepageState.wallpaperState.availableWallpaperHeight
        )

        /// FXIOS-13970: Legacy homepage layout was appearing blank on iOS 15. The root cause was from applying the diffable
        /// data source snapshot before the view had finished it's first layout pass, causing the snapshot to be ignored.
        /// This issue seems to be resolved by the SDK on later iOS versions
        if !didFinishFirstLayout {
            didFinishFirstLayout = true
            store.dispatch(
                HomepageAction(
                    numberOfTopSitesPerRow: numberOfTilesPerRow(for: availableWidth),
                    windowUUID: windowUUID,
                    actionType: HomepageActionType.initialize
                )
            )
        }

        let numberOfTilesPerRow = numberOfTilesPerRow(for: availableWidth)
        guard homepageLens.homepageState.topSitesState.numberOfTilesPerRow != numberOfTilesPerRow else {
            return
        }

        store.dispatch(
            HomepageAction(
                numberOfTopSitesPerRow: numberOfTilesPerRow,
                windowUUID: windowUUID,
                actionType: HomepageActionType.viewDidLayoutSubviews
            )
        )
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        wallpaperView.updateImageForOrientationChange()
        store.dispatch(
            HomepageAction(
                numberOfTopSitesPerRow: numberOfTilesPerRow(for: size.width),
                windowUUID: windowUUID,
                actionType: HomepageActionType.viewWillTransition
            )
        )

        // Center Search: Update visibility on imperative (non-Redux) device rotations
        coordinator.animate(alongsideTransition: { [self] context in
            self.updateEmbeddedSearchBarVisibility(givenViewSize: size)
        }, completion: nil)
    }

    // Called when the homepage is displayed to make sure it's vertical scroll position is persisted.
    // If no scroll position exists for tab, scroll the homepage to the top
    func restoreVerticalScrollOffset(force: Bool = true) {
        let selectedTabUUID = tabManager.selectedTab?.tabUUID
        guard force || activeTabUUID != selectedTabUUID else { return }

        activeTabUUID = selectedTabUUID
        guard let activeTabUUID,
              let homepageScrollOffset = homepageTabStateStore.state(for: activeTabUUID).scrollOffsetY
        else {
            scrollToTop()
            return
        }
        collectionView?.contentOffset.y = homepageScrollOffset
        updateNewsTransitionHeaderProgress()
    }

    func scrollToTop(animated: Bool = false) {
        if let collectionView = collectionView {
            collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.adjustedContentInset.top), animated: animated)
            handleScroll(collectionView, isUserInteraction: false)
        }
    }

    func stopScrollingAndSaveVerticalScrollOffset() {
        guard let collectionView else { return }
        collectionView.setContentOffset(collectionView.contentOffset, animated: false)
        saveVerticalScrollOffset()
    }

    func updateTopContentInset(_ topInset: CGFloat) {
        // Pinned header mode lets BVC represent its status bar overlay as homepage content inset.
        // When disabled, use the legacy zero-inset layout so collection view offsets are not adjusted.
        let shouldPinNewsHeader = featureFlagsProvider.isEnabled(.homepagePinnedHeader)
                                  && featureFlagsProvider.isEnabled(.homepageStoryCategories)
        let effectiveTopInset = shouldPinNewsHeader ? topInset : 0
        guard collectionViewTopContentInset != effectiveTopInset else { return }
        let previousAdjustedTopInset = collectionView?.adjustedContentInset.top ?? collectionViewTopContentInset
        let wasScrolledToTop = collectionView.map { $0.contentOffset.y <= 0 } ?? true
        collectionViewTopContentInset = effectiveTopInset
        updateCollectionViewContentInset()

        guard let collectionView else { return }

        if wasScrolledToTop {
            // Top of scrollable content is always -topInset, e.g. a 54pt top inset means y = -54.
            collectionView.contentOffset.y = -collectionView.adjustedContentInset.top
        } else {
            // Preserve the visible content when BVC chrome changes the collection view's top inset.
            // Example: offset 120 + inset 0 shows normalized y = 120. If inset becomes 54,
            // move offset to 66 so 66 + 54 still shows normalized y = 120.
            let adjustedTopInsetDelta = collectionView.adjustedContentInset.top - previousAdjustedTopInset
            collectionView.contentOffset.y -= adjustedTopInsetDelta
        }
        handleScroll(collectionView, isUserInteraction: false)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        handleScroll(scrollView, isUserInteraction: true)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        lastContentOffsetY = scrollView.contentOffset.y
        handleToolbarStateOnScroll()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        snapNewsTransitionHeaderIfNeeded()
        saveVerticalScrollOffset()
        trackVisibleItemImpressions()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            snapNewsTransitionHeaderIfNeeded()
            saveVerticalScrollOffset()
        }
        trackVisibleItemImpressions()
    }

    private func saveVerticalScrollOffset() {
        guard let activeTabUUID else { return }
        homepageTabStateStore.updateState(for: activeTabUUID) { state in
            state.scrollOffsetY = collectionView?.contentOffset.y
        }
    }

    private func handleScroll(_ scrollView: UIScrollView, isUserInteraction: Bool) {
        updateNewsTransitionHeaderProgress()

        // We only handle status bar overlay alpha if there's a wallpaper applied on the homepage
        if homepageLens.homepageState.wallpaperState.wallpaperConfiguration.hasImage {
            let theme = themeManager.getCurrentTheme(for: windowUUID)
            statusBarScrollDelegate?.scrollViewDidScroll(
                scrollView,
                statusBarFrame: statusBarFrame,
                theme: theme
            )
        }

        // We only want to proceed if content exceeds the frame (aka scrollable),
        // otherwise we will spamming the redux action (GeneralBrowserMiddlewareAction) below
        guard scrollView.contentSize.height > scrollView.frame.height else { return }

        // this action controls the address toolbar's border position, and to prevent spamming redux with actions for every
        // change in content offset, we keep track of lastContentOffsetY to know if the border needs to be updated
        // The logic detects whether there is a transition across the top of the view
        // where scrollView.contentOffset.y is zero.
        if (lastContentOffsetY > 0 && scrollView.contentOffset.y <= 0) ||
            (lastContentOffsetY <= 0 && scrollView.contentOffset.y > 0) {
            lastContentOffsetY = scrollView.contentOffset.y
            store.dispatch(
                GeneralBrowserMiddlewareAction(
                    scrollOffset: scrollView.contentOffset,
                    windowUUID: windowUUID,
                    actionType: GeneralBrowserMiddlewareActionType.websiteDidScroll))
        }
    }

    private func handleToolbarStateOnScroll() {
        // When the user scrolls the homepage (not overlaid on a webpage when searching) we cancel edit mode
        store.dispatch(ToolbarModernAction.cancelEdit(url: nil), forWindowUUID: windowUUID)
    }

    /// Calculates the number of tiles that can fit in a single row based on the available width.
    /// Used for top sites section layout and data filtering.
    /// Must be calculated on main thread only due to use of traitCollection.
    ///
    /// - Parameter availableWidth: The total width available for displaying the tiles, determined by the view's size.
    /// - Returns: The number of tiles that can fit in a single row within the available width.
    private func numberOfTilesPerRow(for availableWidth: CGFloat) -> Int {
        let tiles = HomepageDimensionCalculator.numberOfTopSitesPerRow(
            availableWidth: availableWidth,
            leadingInset: HomepageSectionLayoutProvider.UX.leadingInset(
                traitCollection: traitCollection
            )
        )
        return tiles
    }

    private func getJumpBackInDisplayConfig() -> JumpBackInSectionLayoutConfiguration {
        return HomepageDimensionCalculator.retrieveJumpBackInDisplayInfo(
            traitCollection: traitCollection
        )
    }

    // MARK: - Redux
    func subscribeToRedux() {
        let action = ComponentAction(
            windowUUID: windowUUID,
            actionType: ComponentActionType.addComponent,
            component: .homepage
        )
        store.dispatch(action)

        let uuid = windowUUID
        store.subscribe(self, transform: {
            return $0.select({ appState in
                return HomepageLens(
                    appState: appState,
                    uuid: uuid
                )
            })
        })
    }

    func newState(state: HomepageLens) {
        let previousLens = self.homepageLens
        self.homepageLens = state

        wallpaperView.wallpaperState = state.homepageState.wallpaperState

        if !state.shouldEmbedCenterSearch {
            isCenterSearchBarMovingToTop = false
        }

        // Center Search: Start part one of the animation to move the Center Search proxy bar up to swap with the real
        // address bar at the top of the screen.
        switch state.homepageState.searchBarState.embeddedSearchBarTranslation {
        case .toTop:
            isAnimatingEmbeddedAddressBarView = true

            let isAnimatingCellRemoval = !UIAccessibility.isReduceMotionEnabled && !embeddedAddressBarView.isHidden
            animateCenterSearchBarToTop { [weak self] in
                guard let self else { return }
                store.dispatch(
                    HomepageModernAction.didFinishTranslatingEmbeddedCenterSearchBar(direction: .toTop),
                    forWindowUUID: windowUUID
                )
            }

            if isAnimatingCellRemoval {
                isCenterSearchBarMovingToTop = true
                UIView.animate(
                    withDuration: HomepageUX.centerSearchBarTapAnimationDuration,
                    delay: 0,
                    usingSpringWithDamping: HomepageUX.centerSearchBarSpringDamping,
                    initialSpringVelocity: 0
                ) {
                    self.refreshHomepageDataSourceSnapshot()
                }
            }

        case .backDown:
            animateCenterSearchBarBackDown { [weak self] in
                guard let self else { return }
                store.dispatch(
                    HomepageModernAction.didFinishTranslatingEmbeddedCenterSearchBar(direction: .backDown),
                    forWindowUUID: self.windowUUID
                )
            }

        case nil:
            break
        }

        // Center Search: Start part two of the animation to move the Center Search proxy bar up to swap with the real
        // address bar at the top of the screen. This animation corresponds with a symmetric animation in the BVC.
        //
        // BVC already handles firing the "completed" event for the end of this animation; both BVC and Homepage part
        // two animations should be the same duration, but if not, whichever animation is longest should fire the
        // completed event.
        switch state.homepageState.searchBarState.addressBarSwap {
        case .toTop:
            fadeOutCenterSearchBar { [weak self] in
                self?.isAnimatingEmbeddedAddressBarView = false
            }
        case .backDown:
            fadeInCenterSearchBar {
                // ?
            }
        case nil:
            break
        }

        // Center Search: Update the embedded search bar's visibility, if needed (after animations complete)
        updateEmbeddedSearchBarVisibility(givenViewSize: self.view.bounds.size)


        /// Only refresh the snapshot if the `HomepageState` changed. Avoid reloads for unrelated Redux state updates outside
        /// the `HomepageLens` (these can be triggered by changes in other Redux states, e.g. `ToolbarState`).
        ///
        /// Note: The homepage sections also change depending the `shouldEmbedCenterSearch` lens property outside the
        /// `HomepageState`, so we check for changes there as well.
        if previousLens.homepageState != state.homepageState
           || previousLens.shouldEmbedCenterSearch != state.shouldEmbedCenterSearch {
            let animatingDifferences = state.homepageState.wallpaperState.availableContentHeight
                                       == homepageLens.homepageState.wallpaperState.availableContentHeight

            let refreshSnapshot = { [weak self] in
                self?.refreshHomepageDataSourceSnapshot(
                    animatingDifferences: animatingDifferences
                ) { [weak self] in
                    self?.collectionView?.layoutIfNeeded()
                    self?.updateNewsTransitionHeaderProgress()
                }
            }

            let isCenterSearchVisibilityChanging = previousLens.shouldEmbedCenterSearch != state.shouldEmbedCenterSearch
            if isCenterSearchVisibilityChanging && !UIAccessibility.isReduceMotionEnabled {
                UIView.animate(
                    withDuration: HomepageUX.centerSearchBarTapAnimationDuration,
                    delay: 0,
                    usingSpringWithDamping: HomepageUX.centerSearchBarSpringDamping,
                    initialSpringVelocity: 0
                ) {
                    refreshSnapshot()
                }
            } else {
                refreshSnapshot()
            }
            updateWallpaperConstraints(availableWallpaperHeight: state.homepageState.wallpaperState.availableWallpaperHeight)
        }

        // FXIOS-11523 - Trigger impression when user opens homepage view new tab + scroll to top
        if state.homepageState.telemetryState.shouldTriggerImpression {
            resetTrackedObjects()
            trackVisibleItemImpressions()
        }
    }

    func unsubscribeFromRedux() {
        let action = ComponentAction(
            windowUUID: windowUUID,
            actionType: ComponentActionType.removeComponent,
            component: .homepage
        )
        store.dispatch(action)
    }

    // MARK: - Theming
    func applyTheme() {
        let theme = themeManager.getCurrentTheme(for: windowUUID)
        view.backgroundColor = theme.colors.layer1
        embeddedAddressBarView.applyTheme(theme: theme)
    }

    // MARK: - Layout

    private func configureWallpaperView() {
        view.addSubview(wallpaperView)

        let heightConstraint = wallpaperView.heightAnchor.constraint(
            equalToConstant: homepageLens.homepageState.wallpaperState.availableWallpaperHeight
        )
        let topConstraint = wallpaperView.topAnchor.constraint(equalTo: view.topAnchor)

        wallpaperTopConstraint = topConstraint
        wallpaperHeightConstraint = heightConstraint

        NSLayoutConstraint.activate([
            topConstraint,
            wallpaperView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            wallpaperView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            heightConstraint
        ])

        view.sendSubviewToBack(wallpaperView)
    }

    private func animateCenterSearchBarToTop(completion: @escaping () -> Void) {
        guard !embeddedAddressBarView.isHidden,
              !UIAccessibility.isReduceMotionEnabled
        else {
            completion()
            return
        }

        // Disable the search cell scroll-matching constraint
        embeddedAddressBarViewTopCellConstraint?.isActive = false

        // Create a new constraint to animate the embedded search bar to the BVC's top safe area where the address bar is.
        // UI Hierarchy: Homepage's View > ContentContainer > BVC's View. The BVC's view is what is right beneath the
        // status bar.
        guard let parentContainerLayoutGuide = self.parent?.view.safeAreaLayoutGuide else {
            assertionFailure("Could not get BVC top layout guide for Center Search animation")
            return
        }
        embeddedAddressBarViewTopLayoutConstraint = embeddedAddressBarView.topAnchor.constraint(
            equalTo: parentContainerLayoutGuide.topAnchor,
            constant: AddressToolbarUXConfiguration.locationViewVerticalPaddings(addressBarPosition: .top).top
        )
        embeddedAddressBarViewTopLayoutConstraint?.isActive = true

        // Animate a change in height since the embedded search bar is larger than the real address bar
        embeddedAddressBarView.heightConstraint?.constant = BrowserAddressToolbar.UX.locationHeight

        UIView.animate(
            withDuration: HomepageUX.centerSearchBarTapAnimationDuration,
            delay: 0,
            usingSpringWithDamping: HomepageUX.centerSearchBarSpringDamping,
            initialSpringVelocity: 0,
            animations: {
                // Remove the glass effect to make the embedded bar match the non-glass address bar
                embeddedAddressBarView.removeGlassEffect()

                // Update the view according to the adjusted constraints
                self.view.layoutIfNeeded()
            },
            completion: { _ in
                completion()
            }
        )
    }

    private func fadeOutCenterSearchBar(completion: @escaping () -> Void) {
        // TODO skip animation accessibility
        UIView.animate(
            withDuration: HomepageUX.centerSearchBarSwapDuration,
            animations: {
                self.embeddedAddressBarView.alpha = 0
            }, completion: { _ in
                completion()
            }
        )
    }

    private func fadeInCenterSearchBar(completion: @escaping () -> Void) {
        // TODO skip animation accessibility
        UIView.animate(
            withDuration: HomepageUX.centerSearchBarSwapDuration,
            animations: {
                self.embeddedAddressBarView.alpha = 1
            }, completion: { _ in
                completion()
            }
        )
    }

    private func animateCenterSearchBarBackDown(completion: @escaping () -> Void) {
        guard !embeddedAddressBarView.isHidden,
              !UIAccessibility.isReduceMotionEnabled
        else {
            completion()
            return
        }

        embeddedAddressBarView.alpha = 1

        // Detach constraint to parent VC's top layout guide (allows the bar to slide down to its original place)
        embeddedAddressBarViewTopLayoutConstraint?.isActive = false

        // Animate a change in height since the embedded search bar is larger than the real address bar
        embeddedAddressBarView.heightConstraint?.constant = HomepageUX.centerSearchBarHeight

        // Enable the search cell scroll-matching constraint
        embeddedAddressBarViewTopCellConstraint?.isActive = true

        UIView.animate(
            withDuration: HomepageUX.centerSearchBarTapAnimationDuration,
            delay: 0,
            usingSpringWithDamping: HomepageUX.centerSearchBarSpringDamping,
            initialSpringVelocity: 0,
            animations: {
                // Add back the glass effect to the embedded address bar
                embeddedAddressBarView.addGlassEffect()

                // Update the view according to the adjusted constraints
                self.view.layoutIfNeeded()
            }, completion: { _ in
                completion()
            }
        )
    }

    func updateEmbeddedSearchBarVisibility(givenViewSize viewSize: CGSize) {
        let shouldEmbedCenterSearch = homepageLens.shouldEmbedCenterSearch
                                      || isAnimatingEmbeddedAddressBarView

        // Ideally this would live in the Lens via `CenterSearchEmbedBuilder`, but since we have imperative device rotations
        // (i.e. no Redux events signalling orientation changes), this is a compromise for an app that's not fully on Redux.
        let isOrientationCompatible = CenterSearchEmbedBuilder.isOrientationCompatibleWithCenterSearch(givenSize: viewSize)

        let isShowingCenterSearch = shouldEmbedCenterSearch
                                    && isOrientationCompatible

        embeddedAddressBarView.isHidden = !isShowingCenterSearch
        embeddedAddressBarView.accessibilityElementsHidden = !isShowingCenterSearch

        if !isShowingCenterSearch {
            embeddedAddressBarView.alpha = 1
        }
    }

    private func updateWallpaperConstraints(availableWallpaperHeight: CGFloat) {
        guard let window = view.window else {
            wallpaperHeightConstraint?.constant = availableWallpaperHeight
            wallpaperTopConstraint?.constant = 0
            return
        }

        // Shift up by the homepage view's window offset so wallpaper stays anchored to window top.
        let viewTopOffset = view.convert(CGPoint.zero, to: window).y
        // Height is authoritative from state and already includes the window-relative content offset.
        // With custom wallpapers enabled, the wallpaper expands to the full window height for a better UX.
        wallpaperHeightConstraint?.constant = featureFlagsProvider.isEnabled(.customWallpapers)
            ? window.bounds.height
            : availableWallpaperHeight
        wallpaperTopConstraint?.constant = -viewTopOffset
    }

    private func setupLayout() {
        guard let collectionView else {
            logger.log(
                "Homepage collectionview should not have been nil, something went wrong",
                level: .fatal,
                category: .homepage
            )
            return
        }

        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        view.addSubview(embeddedAddressBarView)

        NSLayoutConstraint.activate(
            [
                embeddedAddressBarView.leadingAnchor.constraint(
                    equalTo: view.safeAreaLayoutGuide.leadingAnchor,
                    constant: HomepageSectionLayoutProvider.UX.standardInset
                ),
                embeddedAddressBarView.trailingAnchor.constraint(
                    equalTo: view.safeAreaLayoutGuide.trailingAnchor,
                    constant: -HomepageSectionLayoutProvider.UX.standardInset
                ),
                embeddedAddressBarView.topAnchor.constraint(
                    greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor
                )
            ]
        )
    }

    private func constrainEmbeddedAddressBar(toSearchBarCell cell: SearchBarCell) {
        guard embeddedAddressBarView.superview != nil else { return }
        embeddedAddressBarViewTopCellConstraint?.isActive = false

        let constraint = embeddedAddressBarView.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        constraint.priority = UILayoutPriority(999)
        embeddedAddressBarViewTopCellConstraint = constraint
        constraint.isActive = true
    }

    private func configureCollectionView() {
        let collectionView = HomepageCollectionView(frame: view.bounds, collectionViewLayout: createLayout())

        HomepageItem.cellTypes.forEach {
            collectionView.register($0, forCellWithReuseIdentifier: $0.cellIdentifier)
        }

        collectionView.registerSupplementary(
            of: UICollectionView.elementKindSectionHeader,
            cellType: LabelButtonHeaderCell.self
        )
        collectionView.registerSupplementary(
            of: UICollectionView.elementKindSectionHeader,
            cellType: NewsTransitionHeaderCell.self
        )

        collectionView.keyboardDismissMode = .onDrag
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.addGestureRecognizer(longPressRecognizer)
        collectionView.showsVerticalScrollIndicator = false
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.backgroundColor = .clear
        collectionView.accessibilityIdentifier = a11y.collectionView
        collectionView.delegate = self
        self.collectionView = collectionView
        updateCollectionViewContentInset()

        view.addSubview(collectionView)
    }

    private func updateCollectionViewContentInset() {
        guard let collectionView else { return }

        collectionView.contentInset = UIEdgeInsets(
            top: collectionViewTopContentInset,
            left: 0,
            bottom: 0,
            right: 0
        )
        collectionView.scrollIndicatorInsets = collectionView.contentInset
    }

    private func createLayout() -> UICollectionViewCompositionalLayout {
        let layout = UICollectionViewCompositionalLayout { [weak self, sectionProvider] (sectionIndex, environment)
            -> NSCollectionLayoutSection? in
            guard let section = self?.dataSource?.snapshot().sectionIdentifiers[safe: sectionIndex] else {
                self?.logger.log(
                    "Section should not have been nil, something went wrong",
                    level: .fatal,
                    category: .homepage,
                    extra: ["Section Index": "\(sectionIndex)"]
                )

                /// FXIOS-10131: Copied over from legacy homepage in that we want to create an empty layout
                /// to avoid an app crash.
                /// However, if we see this path getting hit, then something is wrong and
                /// we should investigate the underlying issues. We should always be able to fetch the section.
                return sectionProvider.makeEmptyLayoutSection()
            }

            let layoutSection = sectionProvider.createLayoutSection(
                for: section,
                with: environment
            )
            return layoutSection
        }
        return layout
    }

    private func configureDataSource() {
        guard let collectionView else {
            logger.log(
                "Homepage collectionview should not have been nil, something went wrong",
                level: .fatal,
                category: .homepage
            )
            return
        }

        dataSource = HomepageDiffableDataSource(
            collectionView: collectionView
        ) { [weak self] (collectionView, indexPath, item) -> UICollectionViewCell? in
            return self?.configureCell(for: item, at: indexPath)
        }

        dataSource?.supplementaryViewProvider = { [weak self] (collectionView, kind, indexPath) in
            return self?.configureSupplementaryCell(with: collectionView, for: kind, at: indexPath)
        }
    }

    private func configureCell(
        for item: HomepageDiffableDataSource.HomeItem,
        at indexPath: IndexPath
    ) -> UICollectionViewCell {
        switch item {
        case .header(let state, let logoTextColor, let showiPadSetup):
            return configuredCell(cellType: HomepageHeaderCell.self, at: indexPath) { cell in
                cell.configure(
                    headerState: state,
                    showiPadSetup: showiPadSetup,
                    logoTextColor: logoTextColor,
                    tipPresenter: self
                )
                cell.applyTheme(theme: currentTheme)
            }
        case .privacyNotice:
            if featureFlagsProvider.isEnabled(.touNotificationRedesign) {
                return configuredCell(cellType: PrivacyNoticeCell.self, at: indexPath) { cell in
                    configurePrivacyNoticeCell(cell: cell)
                }
            } else {
                return configuredCell(cellType: LegacyPrivacyNoticeCell.self, at: indexPath) { cell in
                    configureLegacyPrivacyNoticeCell(cell: cell)
                }
            }
        case .notificationCard:
            return configuredCell(cellType: NotificationCardCell.self, at: indexPath) { cell in
                configureNotificationCardCell(cell: cell)
            }
        case .messageCard(let config):
            return configuredCell(cellType: HomepageMessageCardCell.self, at: indexPath) { cell in
                cell.configure(with: config, windowUUID: windowUUID, theme: currentTheme)
            }
        case .topSite(let site, let textColor):
            return configuredCell(cellType: TopSiteCell.self, at: indexPath) { cell in
                cell.configure(site, position: indexPath.row, theme: currentTheme, textColor: textColor)
            }
        case .addShortcutTile(let textColor):
            return configuredCell(cellType: TopSiteCell.self, at: indexPath) { cell in
                cell.configureAddShortcutTile(theme: currentTheme, textColor: textColor)
            }
        case .topSiteEmpty:
            return configuredCell(cellType: EmptyTopSiteCell.self, at: indexPath) { cell in
                cell.applyTheme(theme: currentTheme)
            }
        case .searchBar:
            return configuredCell(cellType: SearchBarCell.self, at: indexPath) { cell in
                cell.applyTheme(theme: currentTheme)
                constrainEmbeddedAddressBar(toSearchBarCell: cell)
            }
        case .jumpBackIn(let tab):
            return configuredCell(cellType: JumpBackInCell.self, at: indexPath) { cell in
                cell.configure(config: tab, theme: currentTheme)
            }
        case .jumpBackInSyncedTab(let config):
            return configureSyncedTabCell(config, item: item, at: indexPath)
        case .trackerBlockerModule(let count):
            return configuredCell(
                cellType: TrackerBlockerModuleCell.self,
                at: indexPath
            ) { cell in
                cell.configure(
                    count: count,
                    theme: currentTheme,
                    onTap: { [weak self] in
                        self?.navigateToTrackerBlocker()
                    }
                )
            }
        case .bookmark(let item):
            return configuredCell(cellType: BookmarksCell.self, at: indexPath) { cell in
                cell.configure(config: item, theme: currentTheme)
            }
        case .merino(let story, _):
            return configureMerinoCell(story, at: indexPath)
        case .spacer:
            return configuredCell(cellType: HomepageSpacerCell.self, at: indexPath) { _ in }
        }
    }

    private func configuredCell<T: UICollectionViewCell & ReusableCell>(
        cellType: T.Type,
        at indexPath: IndexPath,
        configure: (T) -> Void
    ) -> UICollectionViewCell {
        guard let cell = collectionView?.dequeueReusableCell(cellType: cellType, for: indexPath) else {
            return UICollectionViewCell()
        }
        configure(cell)
        return cell
    }

    private func configurePrivacyNoticeCell(cell: PrivacyNoticeCell) {
        cell.configure(theme: currentTheme,
                       closeButtonAction: { [weak self] in
                           self?.dispatchPrivacyNoticeCloseButtonTapped()
                       },
                       linkAction: { [weak self] url in
                           self?.dispatchPrivacyNoticeLinkTapped(url: url)
                       }
        )
    }

    private func configureLegacyPrivacyNoticeCell(cell: LegacyPrivacyNoticeCell) {
        cell.configure(theme: currentTheme,
                       closeButtonAction: { [weak self] in
                           self?.dispatchPrivacyNoticeCloseButtonTapped()
                       },
                       linkAction: { [weak self] url in
                           self?.dispatchPrivacyNoticeLinkTapped(url: url)
                       }
        )
    }

    private func configureNotificationCardCell(cell: NotificationCardCell) {
        cell.configure(windowUUID: windowUUID,
                       themeManager: themeManager,
                       enableButtonAction: { [weak self] in
                           self?.dispatchNotificationCardEnableButtonTapped()
                       },
                       closeButtonAction: { [weak self] in
                           self?.dispatchNotificationCardCloseButtonTapped()
                       })
    }

    private func configureSyncedTabCell(
        _ config: JumpBackInSyncedTabConfiguration,
        item: HomepageItem,
        at indexPath: IndexPath
    ) -> UICollectionViewCell {
        return configuredCell(cellType: SyncedTabCell.self, at: indexPath) { cell in
            cell.configure(
                configuration: config,
                theme: currentTheme,
                onTapShowAllAction: { [weak self] in
                    self?.navigateToTabTray(with: .syncedTabs)
                },
                onOpenSyncedTabAction: { [weak self] url in
                    guard let self else { return }
                    self.navigateToNewTab(with: url)
                    self.sendItemActionWithTelemetryExtras(item: item, actionType: .didSelectItem)
                }
            )
            prepareSyncedTabContextualHint(onCell: cell)
        }
    }

    private func configureMerinoCell(
        _ story: MerinoStoryConfiguration,
        at indexPath: IndexPath
    ) -> UICollectionViewCell {
        let position = indexPath.item + 1
        let currentSection = dataSource?.snapshot().sectionIdentifiers[indexPath.section] ?? .pocket(.clear)
        let totalCount = dataSource?.snapshot().numberOfItems(inSection: currentSection)

        return configuredCell(cellType: StoryCell.self, at: indexPath) { cell in
            cell.configure(story: story, theme: currentTheme, position: position, totalCount: totalCount)
        }
    }

    private func configureSupplementaryCell(
        with collectionView: UICollectionView,
        for kind: String,
        at indexPath: IndexPath
    ) -> UICollectionReusableView? {
        switch kind {
        case UICollectionView.elementKindSectionHeader:
            guard let section = dataSource?.sectionIdentifier(for: indexPath.section) else {
                self.logger.log(
                    "Section should not have been nil, something went wrong",
                    level: .fatal,
                    category: .homepage
                )
                return UICollectionReusableView()
            }

            if case .pocket = section,
               SectionHeaderConfiguration.merino.style == .newsAffordance {
                guard let newsTransitionHeaderCell = collectionView.dequeueSupplementary(
                    of: kind,
                    cellType: NewsTransitionHeaderCell.self,
                    for: indexPath
                ) else {
                    return UICollectionReusableView()
                }
                return configureNewsTransitionHeader(
                    with: collectionView,
                    at: indexPath,
                    with: newsTransitionHeaderCell
                )
            }

            guard let sectionHeaderView = collectionView.dequeueSupplementary(
                of: kind,
                cellType: LabelButtonHeaderCell.self,
                for: indexPath
            ) else {
                return UICollectionReusableView()
            }

            return self.configureSectionHeader(for: section, with: sectionHeaderView)
        default:
            return nil
        }
    }

    private func configureNewsTransitionHeader(
        with collectionView: UICollectionView,
        at indexPath: IndexPath,
        with newsTransitionHeaderCell: NewsTransitionHeaderCell
    ) -> NewsTransitionHeaderCell {
        let transitionEnabled = isNewsTransitionEnabled()
        newsTransitionHeaderCell.configure(
            sectionHeaderConfiguration: SectionHeaderConfiguration.merino,
            textColor: homepageLens.homepageState.wallpaperState.wallpaperConfiguration.textColor,
            theme: currentTheme,
            transitionEnabled: transitionEnabled,
            categories: homepageLens.homepageState.merinoState.availableCategories,
            selectedNewsfeedCategoryID: currentHomepageTabState.selectedNewsfeedCategoryID,
            newsfeedCategoryPickerOffsetX: currentHomepageTabState.newsfeedCategoryPickerOffsetX,
            onCategoryPickerScroll: { [weak self] offsetX in
                self?.updateNewsfeedCategoryPickerOffsetX(offsetX)
            },
            onNewsAffordanceTap: { [weak self] in
                self?.scrollNewsfeedToTop(onlyIfScrolledPastHeader: false, animated: true)
            },
            onSelection: { [weak self] selectedNewsfeedCategoryID in
                self?.updatedSelectedNewsfeedCategory(selectedNewsfeedCategoryID: selectedNewsfeedCategoryID)
            }
        )
        newsTransitionHeaderCell.setTransitionProgress(newsTransitionProgress())
        return newsTransitionHeaderCell
    }

    private func configureSectionHeader(
        for section: HomepageSection,
        with sectionLabelCell: LabelButtonHeaderCell
    ) -> LabelButtonHeaderCell? {
        switch section {
        case .topSites(let textColor, _, _):
            sectionLabelCell.configure(
                sectionHeaderConfiguration: SectionHeaderConfiguration.topSites,
                moreButtonAction: { [weak self] _ in
                    self?.navigateToShortcutsLibrary()
                },
                textColor: textColor,
                theme: currentTheme
            )
            return sectionLabelCell
        case .jumpBackIn(let textColor, _):
            sectionLabelCell.configure(
                sectionHeaderConfiguration: SectionHeaderConfiguration.jumpBackIn,
                moreButtonAction: { [weak self] _ in
                    self?.navigateToTabTray(with: .tabs)
                },
                textColor: textColor,
                theme: currentTheme
            )
            prepareJumpBackInContextualHint(onView: sectionLabelCell)
            return sectionLabelCell
        case .bookmarks(let textColor):
            sectionLabelCell.configure(
                sectionHeaderConfiguration: SectionHeaderConfiguration.bookmarks,
                moreButtonAction: { [weak self] _ in
                    self?.navigateToBookmarksPanel()
                },
                textColor: textColor,
                theme: currentTheme
            )
            return sectionLabelCell
        case .pocket(let textColor):
            sectionLabelCell.configure(
                sectionHeaderConfiguration: SectionHeaderConfiguration.merino,
                textColor: textColor,
                theme: currentTheme
            )
            return sectionLabelCell
        default:
            return nil
        }
    }

    /// Updates the `NewsTransitionHeaderCell`s transition progress
    private func updateNewsTransitionHeaderProgress() {
        // We only want the stories header to transition if there is enough empty space on the homepage,
        // which is denoted by the existence of the spacer
        let transitionEnabled = isNewsTransitionEnabled()
        let transitionProgress = newsTransitionProgress()

        guard let headerView = getNewsTransitionHeader()  else { return }
        headerView.setTransitionEnabled(transitionEnabled)
        headerView.setTransitionProgress(transitionProgress)
        headerView.setEmbeddedAddressBarOffset(
            embeddedAddressBarOverlap(with: headerView)
        )
    }

    private func embeddedAddressBarOverlap(with headerView: UIView) -> CGFloat {
        // Center Search can affect the visibility of `embeddedAddressBarView`, so check its computed visibility here first
        guard !embeddedAddressBarView.isHidden,
              embeddedAddressBarView.superview != nil
        else { return 0 }

        let barBottom = embeddedAddressBarView.convert(embeddedAddressBarView.bounds, to: view).maxY
        let headerTop = headerView.convert(headerView.bounds, to: view).minY
        return min(max(barBottom - headerTop, 0), embeddedAddressBarView.bounds.height)
    }

    /// Returns whether there is enough room at the bottom of the unscrolled homepage for the header to transition.
    /// This is determined by the existence of the spacer with a meaningful height
    private func isNewsTransitionEnabled() -> Bool {
        guard SectionHeaderConfiguration.merino.style == .newsAffordance,
              let collectionView,
              let spacerSectionIndex = dataSource?.snapshot().sectionIdentifiers.firstIndex(where: {
                  if case .spacer = $0 {
                      return true
                  }
                  return false
              }),
              let spacerAttributes = collectionView.layoutAttributesForItem(at: IndexPath(item: 0,
                                                                                          section: spacerSectionIndex))
        else {
            return true
        }

        return spacerAttributes.size.height > 0.1
    }

    /// Converts the homepage's vertical scroll offset into normalized transition progress for the
    /// stories header crossfade, clamping the result to the 0...1 range over the fixed transition distance.
    private func newsTransitionProgress() -> CGFloat {
        guard let collectionView else { return 0 }

        let normalizedOffset = collectionView.contentOffset.y + collectionView.adjustedContentInset.top
        let progress = normalizedOffset / NewsTransitionHeaderCell.UX.transitionDistance
        return min(max(progress, 0), 1)
    }

    /// Snaps the news transition header to either the start or end of the transition when scrolling stops mid-transition.
    private func snapNewsTransitionHeaderIfNeeded() {
        guard isNewsTransitionEnabled(), let collectionView else { return }

        let normalizedOffset = collectionView.contentOffset.y + collectionView.adjustedContentInset.top
        guard let targetNormalizedOffset = NewsTransitionHeaderCell.UX.snappedTransitionOffset(for: normalizedOffset)
        else { return }

        let targetOffset = CGPoint(x: collectionView.contentOffset.x,
                                   y: targetNormalizedOffset - collectionView.adjustedContentInset.top)
        collectionView.setContentOffset(targetOffset, animated: true)
        updateNewsTransitionHeaderProgress()
    }

    // MARK: - Screenshotable

    func screenshot(bounds: CGRect) -> UIImage? {
        let renderer = UIGraphicsImageRenderer(size: bounds.size)

        return renderer.image { context in
            themeManager.getCurrentTheme(for: windowUUID).colors.layer1.setFill()
            context.fill(CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height))
            let viewOrigin = CGPoint(x: bounds.origin.x, y: -bounds.origin.y)
            let wallpaperFrame = wallpaperView.frame.offsetBy(dx: viewOrigin.x, dy: viewOrigin.y)
            // Draw the wallpaper separately with the same geometry as on screen, so it matches the live homepage
            // during tab transitions. The image keeps going below its frame to fill the space under the homepage.
            wallpaperView.drawWallpaper(
                aspectFilling: wallpaperFrame,
                clippedTo: CGRect(
                    x: wallpaperFrame.minX,
                    y: wallpaperFrame.minY,
                    width: wallpaperFrame.width,
                    height: max(wallpaperFrame.height, bounds.height - wallpaperFrame.minY)
                )
            )

            // Skip the wallpaper view so it isn't drawn a second time with different geometry
            for subview in view.subviews where subview !== wallpaperView && !subview.isHidden && subview.alpha > 0 {
                subview.drawHierarchy(
                    in: subview.frame.offsetBy(dx: viewOrigin.x, dy: viewOrigin.y),
                    afterScreenUpdates: false
                )
            }
        }
    }

    func screenshot(quality: CGFloat) -> UIImage? {
        return screenshot(bounds: view.bounds)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if traitCollection.preferredContentSizeCategory != previousTraitCollection?.preferredContentSizeCategory {
            // Wait for a layout pass so the header has its correct height before determining
            // whether the transition should be enabled.
            DispatchQueue.main.async { [weak self] in
                self?.updateNewsTransitionHeaderProgress()
            }
        }

        store.dispatch(
            HomepageAction(
                windowUUID: windowUUID,
                actionType: HomepageActionType.traitCollectionDidChange
            )
        )
    }

    // MARK: Tap Gesture Recognizer
    private func addTapGestureRecognizerToDismissKeyboard() {
        // We want any interaction with the homepage to dismiss the keyboard, including taps
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)
    }

    @objc
    func dismissKeyboard() {
        // Leaving overlay mode also removes the homepage when it is shown over a website
        guard overlayManager.inOverlayMode else { return }

        overlayManager.cancelEditing(shouldCancelLoading: false)
    }

    // MARK: Long Press (Photon Action Sheet)
    private lazy var longPressRecognizer: UILongPressGestureRecognizer = {
        return UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress))
    }()

    @objc
    private func handleLongPress(_ longPressGestureRecognizer: UILongPressGestureRecognizer) {
        guard longPressGestureRecognizer.state == .began else { return }
        let point = longPressGestureRecognizer.location(in: collectionView)
        guard let indexPath = collectionView?.indexPathForItem(at: point),
              let item = dataSource?.itemIdentifier(for: indexPath),
              let section = dataSource?.sectionIdentifier(for: indexPath.section),
              let sourceView = collectionView?.cellForItem(at: indexPath)
        else {
            self.logger.log(
                "Context menu handling skipped: No valid indexPath, item, section or sourceView found at \(point)",
                level: .debug,
                category: .homepage
            )
            return
        }

        // Skip top sites since it uses native UIMenu
        if case .topSites = section {
            return
        }
        if section.canHandleLongPress && item.canHandleLongPress {
            navigateToContextMenu(for: item, sourceView: sourceView)
        }
    }

    private func navigateToPocketLearnMore() {
        store.dispatch(
            NavigationBrowserAction(
                navigationDestination: NavigationDestination(
                    .link,
                    url: MerinoState.Constants.footerURL,
                    visitType: .link
                ),
                windowUUID: self.windowUUID,
                actionType: NavigationBrowserActionType.tapOnLink
            )
        )
    }

    private func navigateToContextMenu(for item: HomepageItem, sourceView: UIView? = nil) {
        let configuration = ContextMenuConfiguration(
            site: getSiteForContextMenu(for: item),
            menuType: MenuType(homepageItem: item),
            sourceView: sourceView,
            toastContainer: toastContainer
        )
        store.dispatch(
            NavigationBrowserAction(
                navigationDestination: NavigationDestination(.contextMenu, contextMenuConfiguration: configuration),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.longPressOnCell
            )
        )
    }

    private func navigateToTabTray(with type: TabTrayPanelType) {
        dispatchNavigationBrowserAction(
            with: NavigationDestination(.tabTray(type)),
            actionType: NavigationBrowserActionType.tapOnJumpBackInShowAllButton
        )
    }

    private func navigateToNewTab(with url: URL) {
        let destination = NavigationDestination(
            .newTab,
            url: url,
            isPrivate: false,
            selectNewTab: true
        )
        self.dispatchNavigationBrowserAction(with: destination, actionType: NavigationBrowserActionType.tapOnCell)
    }

    private func navigateToTrackerBlocker() {
        guard featureFlagsProvider.isEnabled(.privacyDashboard) else { return }
        dispatchNavigationBrowserAction(
            with: NavigationDestination(.trackerBlockerSheet),
            actionType: NavigationBrowserActionType.tapOnCell
        )
    }

    private func navigateToBookmarksPanel() {
        store.dispatch(
            NavigationBrowserAction(
                navigationDestination: NavigationDestination(.bookmarksPanel),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnBookmarksShowMoreButton
            )
        )
    }

    private func navigateToShortcutsLibrary() {
        store.dispatch(
            NavigationBrowserAction(
                navigationDestination: NavigationDestination(.shortcutsLibrary),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnShortcutsShowAllButton
            )
        )
    }

    private func dispatchNavigationBrowserAction(with destination: NavigationDestination, actionType: ActionType) {
        store.dispatch(
            NavigationBrowserAction(
                navigationDestination: destination,
                windowUUID: self.windowUUID,
                actionType: actionType
            )
        )
    }

    private func dispatchOpenPocketAction(at index: Int, actionType: ActionType) {
        let config = OpenPocketTelemetryConfig(
            isZeroSearch: homepageLens.homepageState.telemetryState.isZeroSearch,
            position: index
        )
        store.dispatch(
            MerinoAction(
                telemetryConfig: config,
                windowUUID: self.windowUUID,
                actionType: actionType
            )
        )
    }

    private func dispatchTopSitesAction(at index: Int, config: TopSiteConfiguration, actionType: ActionType) {
        let config = TopSitesTelemetryConfig(
            isZeroSearch: homepageLens.homepageState.telemetryState.isZeroSearch,
            position: index,
            topSiteConfiguration: config
        )
        store.dispatch(
            TopSitesAction(
                telemetryConfig: config,
                windowUUID: self.windowUUID,
                actionType: actionType
            )
        )
    }

    private func dispatchPrivacyNoticeCloseButtonTapped() {
        store.dispatch(
            HomepageAction(
                windowUUID: self.windowUUID,
                actionType: HomepageActionType.privacyNoticeCloseButtonTapped
            )
        )
    }

    private func dispatchNotificationCardEnableButtonTapped() {
        store.dispatch(
            HomepageAction(
                windowUUID: self.windowUUID,
                actionType: HomepageActionType.notificationCardEnableButtonTapped
            )
        )
    }

    private func dispatchNotificationCardCloseButtonTapped() {
        store.dispatch(
            HomepageAction(
                windowUUID: self.windowUUID,
                actionType: HomepageActionType.notificationCardCloseButtonTapped
            )
        )
    }

    private func dispatchPrivacyNoticeLinkTapped(url: URL) {
        store.dispatch(
            NavigationBrowserAction(
                navigationDestination: NavigationDestination(.privacyNoticeLink(url)),
                windowUUID: windowUUID,
                actionType: NavigationBrowserActionType.tapOnPrivacyNoticeLink
            )
        )
    }

    private func updatedSelectedNewsfeedCategory(selectedNewsfeedCategoryID: String?) {
        guard let activeTabUUID else { return }

        // If the user switches categories while scrolled through the newsfeed, jump back to the
        // offset where the pinned news header sits at the top before replacing the story items.
        scrollNewsfeedToTop()

        homepageTabStateStore.updateState(for: activeTabUUID) { state in
            state.selectedNewsfeedCategoryID = selectedNewsfeedCategoryID
        }
        refreshHomepageDataSourceSnapshot()
    }

    private func updateNewsfeedCategoryPickerOffsetX(_ newsfeedCategoryPickerOffsetX: CGFloat) {
        guard let activeTabUUID else { return }
        homepageTabStateStore.updateState(for: activeTabUUID) { state in
            state.newsfeedCategoryPickerOffsetX = newsfeedCategoryPickerOffsetX
        }
    }

    private func refreshHomepageDataSourceSnapshot(animatingDifferences: Bool = true,
                                                   completion: (() -> Void)? = nil) {
        // Ideally this would live in the Lens via `CenterSearchEmbedBuilder`, but since we have imperative device rotations
        // (i.e. no Redux events signalling orientation changes), this is a compromise for an app that's not fully on Redux.
        let isOrientationCompatible = CenterSearchEmbedBuilder.isOrientationCompatibleWithCenterSearch(
            givenSize: self.view.bounds.size
        )

        dataSource?.updateSnapshot(
            lens: homepageLens,
            isOrientationCompatibleWithCenterSearch: isOrientationCompatible && !isCenterSearchBarMovingToTop,
            selectedNewsfeedCategoryID: currentHomepageTabState.selectedNewsfeedCategoryID,
            jumpBackInDisplayConfig: getJumpBackInDisplayConfig(),
            showiPadSetup: shouldUseiPadSetup(),
            animatingDifferences: animatingDifferences
        ) {
            completion?()
        }
    }

    /// Applies the active `HomepageTabState`'s relevant properties to the category picker without rebuilding the section.
    /// This keeps the category picker selection and horizontal offset in sync across tab switches
    private func updateNewsHeaderPickerState() {
        guard let headerView = getNewsTransitionHeader() else { return }
        headerView.updatePickerState(
            selectedNewsfeedCategoryID: currentHomepageTabState.selectedNewsfeedCategoryID,
            newsfeedCategoryPickerOffsetX: currentHomepageTabState.newsfeedCategoryPickerOffsetX
        )
    }

    private func scrollNewsfeedToTop(onlyIfScrolledPastHeader: Bool = true, animated: Bool = false) {
        guard let activeTabUUID,
              let collectionView,
              let targetOffsetY = newsfeedHeaderPinnedOffsetY()
        else { return }

        guard !onlyIfScrolledPastHeader || collectionView.contentOffset.y > targetOffsetY else { return }

        let targetOffset = CGPoint(x: collectionView.contentOffset.x, y: targetOffsetY)
        collectionView.setContentOffset(targetOffset, animated: animated)
        homepageTabStateStore.updateState(for: activeTabUUID) { state in
            state.scrollOffsetY = targetOffsetY
        }
    }

    private func newsfeedHeaderPinnedOffsetY() -> CGFloat? {
        guard let collectionView,
              let pocketSectionIndex = dataSource?.snapshot().sectionIdentifiers.firstIndex(where: {
                  if case .pocket = $0 { return true }
                  return false
              })
        else {
            return nil
        }

        let headerIndexPath = IndexPath(item: 0, section: pocketSectionIndex)
        let firstStoryIndexPath = IndexPath(item: 0, section: pocketSectionIndex)
        guard let firstStoryAttributes = collectionView.layoutAttributesForItem(at: firstStoryIndexPath),
              let headerAttributes = collectionView.collectionViewLayout.layoutAttributesForSupplementaryView(
                  ofKind: UICollectionView.elementKindSectionHeader,
                  at: headerIndexPath
              )
        else {
            return nil
        }

        // The pinned position is the header's natural minY adjusted for the collection view's top inset.
        // Derive it from the first story cell so the calculation stays aligned with compositional layout spacing.
        let naturalHeaderMinY = firstStoryAttributes.frame.minY
            - HomepageSectionLayoutProvider.UX.headerSectionSpacing
            - headerAttributes.frame.height
        return naturalHeaderMinY - collectionView.adjustedContentInset.top
    }

    private func getNewsTransitionHeader() -> NewsTransitionHeaderCell? {
        guard let collectionView,
              let pocketSectionIndex = dataSource?.snapshot().sectionIdentifiers.firstIndex(where: {
                  if case .pocket = $0 { return true }
                  return false
              })
        else {
            return nil
        }

        return collectionView.supplementaryView(
            forElementKind: UICollectionView.elementKindSectionHeader,
            at: IndexPath(item: 0, section: pocketSectionIndex)
        ) as? NewsTransitionHeaderCell
    }

    private func getSiteForContextMenu(for item: HomepageItem) -> Site? {
        switch item {
        case .topSite(let state, _):
            return state.site
        case .jumpBackIn(let config):
            return Site.createBasicSite(url: config.siteURL, title: config.titleText)
        case .jumpBackInSyncedTab(let config):
            return Site.createBasicSite(url: config.url.absoluteString, title: config.titleText)
        case .bookmark(let state):
            return Site.createBasicSite(url: state.site.url, title: state.site.title)
        case .merino(let state, _):
            return Site.createBasicSite(url: state.url?.absoluteString ?? "", title: state.title)
        default:
            return nil
        }
    }

    // MARK: - UICollectionViewDelegate
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let item = dataSource?.itemIdentifier(for: indexPath) else {
            self.logger.log(
                "Item selected at \(indexPath) but does not navigate anywhere",
                level: .debug,
                category: .homepage
            )
            return
        }
        switch item {
        case .addShortcutTile:
            presentAddShortcutAlert()
        case .topSite(let config, _):
            dispatchDidSelectCardItemAction(with: item)
            let destination = NavigationDestination(
                .link,
                url: config.site.url.asURL,
                isGoogleTopSite: config.isGoogleURL,
                visitType: .link
            )
            dispatchNavigationBrowserAction(with: destination, actionType: NavigationBrowserActionType.tapOnCell)
            dispatchTopSitesAction(
                at: indexPath.item,
                config: config,
                actionType: TopSitesActionType.tapOnHomepageTopSitesCell
            )
        case .searchBar:
            dispatchDidSelectCardItemAction(with: item)
            // Center Search: Start animating the proxy center search bar up to replace the real address bar.
             store.dispatch(HomepageModernAction.didTapEmbeddedCenterSearchBar, forWindowUUID: windowUUID)
        case .jumpBackIn(let config):
            guard let tab = tabManager.getTabForUUID(uuid: config.tabUUID) else {
                logger.log(
                    "Jump Back In tab \(config.tabUUID) selected but no longer exists",
                    level: .warning,
                    category: .homepage
                )
                return
            }
            dispatchDidSelectCardItemAction(with: item)
            store.dispatch(
                JumpBackInAction(
                    tab: tab,
                    windowUUID: self.windowUUID,
                    actionType: JumpBackInActionType.tapOnCell
                )
            )
        case .bookmark(let config):
            dispatchDidSelectCardItemAction(with: item)
            let destination = NavigationDestination(
                .link,
                url: URIFixup.getURL(config.site.url),
                isGoogleTopSite: false,
                visitType: .bookmark
            )
            dispatchNavigationBrowserAction(with: destination, actionType: NavigationBrowserActionType.tapOnCell)
        case .merino(let story, _):
            dispatchDidSelectCardItemAction(with: item)
            let destination = NavigationDestination(
                .link,
                url: story.url,
                visitType: .link
            )
            dispatchNavigationBrowserAction(with: destination, actionType: NavigationBrowserActionType.tapOnCell)
            dispatchOpenPocketAction(at: indexPath.item, actionType: MerinoActionType.tapOnHomepageMerinoCell)
        default:
            return
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        previewForHighlightingContextMenuWithConfiguration configuration: UIContextMenuConfiguration
    ) -> UITargetedPreview? {
        guard let indexPath = configuration.identifier as? IndexPath else { return nil }
        return targetedPreview(for: indexPath)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        previewForDismissingContextMenuWithConfiguration configuration: UIContextMenuConfiguration
    ) -> UITargetedPreview? {
        guard let indexPath = configuration.identifier as? IndexPath else { return nil }
        return targetedPreview(for: indexPath)
    }

    private func targetedPreview(for indexPath: IndexPath) -> UITargetedPreview? {
        guard let topSiteCell = collectionView?.cellForItem(at: indexPath) as? TopSiteCell else {
            return nil
        }

        let view = topSiteCell.rootContainer
        // `UITargetedPreview(view:)` throws if the view isn't in a window.
        guard view.window != nil else { return nil }
        let parameters = UIPreviewParameters()
        parameters.visiblePath = topSiteCell.contextMenuPreviewPath
        return UITargetedPreview(view: view, parameters: parameters)
    }

    func collectionView(_ collectionView: UICollectionView,
                        contextMenuConfigurationForItemAt indexPath: IndexPath,
                        point: CGPoint) -> UIContextMenuConfiguration? {
        guard let dataSource,
              let section = dataSource.sectionIdentifier(for: indexPath.section),
              section.canHandleLongPress,
              let item = dataSource.itemIdentifier(for: indexPath),
              item.canHandleLongPress,
              let menu = nativeMenuHelper.menu(for: item, sourceView: collectionView.cellForItem(at: indexPath))
        else { return nil }

        return UIContextMenuConfiguration(identifier: indexPath as NSCopying, previewProvider: nil) { _ in menu }
    }

    /// Called instead of the single-item method on iOS 16+. Empty `indexPaths` means empty space was long pressed.
    @available(iOS 16.0, *)
    func collectionView(_ collectionView: UICollectionView,
                        contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
                        point: CGPoint) -> UIContextMenuConfiguration? {
        guard let indexPath = indexPaths.first else {
            guard featureFlagsProvider.isEnabled(.customWallpapers) else { return nil }
            let menu = nativeMenuHelper.emptySpaceMenu()
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in menu }
        }
        return self.collectionView(collectionView, contextMenuConfigurationForItemAt: indexPath, point: point)
    }

    private func presentAddShortcutAlert() {
        let alert = UIAlertController.addShortcutAlert { [weak self] url in
            self?.addPinnedShortcut(url: url)
        }
        present(alert, animated: true)
    }

    private func addPinnedShortcut(url: URL) {
        let site = Site.createBasicSite(
            url: url.absoluteString,
            title: url.shortDisplayString.capitalized
        )
        profile.pinnedSites.addPinnedTopSite(site)
        store.dispatch(
            TopSitesAction(
                shortcutPinnedSource: .homescreenButton,
                windowUUID: windowUUID,
                actionType: TopSitesActionType.shortcutPinned
            )
        )
    }

    /// Sends telemetry data associated with tapping on a card item. The jump back in synced card item
    /// is handled differently due to how tapping is handled for the cell. See `onOpenSyncedTabAction` in this file.
    private func dispatchDidSelectCardItemAction(with item: HomepageItem) {
        if case .jumpBackInSyncedTab = item { return }
        sendItemActionWithTelemetryExtras(item: item, actionType: .didSelectItem)
    }

    /// Sends generic telemetry extras to middleware, sends additional extras `topSitesTelemetryConfig` for sponsored sites
    private func sendItemActionWithTelemetryExtras(
        item: HomepageItem,
        actionType: HomepageActionType,
        topSitesTelemetryConfig: TopSitesTelemetryConfig? = nil
    ) {
        let telemetryExtras = HomepageTelemetryExtras(
            itemType: item.telemetryItemType,
            topSitesTelemetryConfig: topSitesTelemetryConfig
        )
        store.dispatch(
            HomepageAction(
                telemetryExtras: telemetryExtras,
                windowUUID: windowUUID,
                actionType: actionType
            )
        )
    }

    /// Used to track impressions. If the user has already seen the item on the homepage, we only record the impression once.
    /// We want to track at initial seen as well as when users scrolls.
    /// A throttle is added in order to capture what the users has seen. When we scroll to top programmatically,
    /// the impressions were being tracked, but to match user's perspective, we add a throttle to delay.
    /// Time complexity: O(n) due to iterating visible items.
    private func trackVisibleItemImpressions() {
        trackingImpressionsThrottler.throttle { [self] in
            ensureMainThread {
                guard let collectionView = self.collectionView else {
                    self.logger.log(
                        "Homepage collectionview should not have been nil, unable to track impression",
                        level: .warning,
                        category: .homepage
                    )
                    return
                }
                for indexPath in collectionView.indexPathsForVisibleItems {
                    guard let section = self.dataSource?.sectionIdentifier(for: indexPath.section),
                          let item = self.dataSource?.itemIdentifier(for: indexPath) else { continue }
                    self.handleTrackingImpressions(for: section, with: item, at: indexPath.item)
                }
            }
        }
    }

    /// We want to capture generic section impressions,
    /// but we also need to handle capturing individual sponsored tiles impressions
    private func handleTrackingImpressions(for section: HomepageSection, with item: HomepageItem, at index: Int) {
        handleTrackingTopSitesImpression(for: item, at: index)
        handleTrackingSectionImpression(for: section, with: item)
    }

    private func handleTrackingTopSitesImpression(for item: HomepageItem, at index: Int) {
        guard !alreadyTrackedTopSites.contains(item) else { return }
        alreadyTrackedTopSites.insert(item)
        guard case .topSite(let config, _) = item else { return }
        dispatchTopSitesAction(at: index, config: config, actionType: TopSitesActionType.topSitesSeen)
    }

    private func handleTrackingSectionImpression(for section: HomepageSection, with item: HomepageItem) {
        guard !alreadyTrackedSections.contains(section) else { return }
        alreadyTrackedSections.insert(section)
        sendItemActionWithTelemetryExtras(item: item, actionType: HomepageActionType.sectionSeen)
    }

    private func resetTrackedObjects() {
        alreadyTrackedSections.removeAll()
        alreadyTrackedTopSites.removeAll()
    }

    // MARK: - UIPopoverPresentationControllerDelegate - Context Hints (CFR)
    func popoverPresentationController(
        _ popoverPresentationController: UIPopoverPresentationController,
        willRepositionPopoverTo rect: UnsafeMutablePointer<CGRect>,
        in view: AutoreleasingUnsafeMutablePointer<UIView>
    ) {
        // Do not dismiss if the popover is a CFR when device is rotated
        guard !jumpBackInContextualHintViewController.isPresenting &&
                !syncTabContextualHintViewController.isPresenting else { return }
        popoverPresentationController.presentedViewController.dismiss(animated: false, completion: nil)
    }

    func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
        return true
    }

    private func prepareJumpBackInContextualHint(onView headerView: LabelButtonHeaderCell) {
        guard jumpBackInContextualHintViewController.shouldPresentHint(),
              dataSource?.snapshot().sectionIdentifiers.contains(where: {
                  if case .messageCard = $0 { return true }
                  return false
              }) == nil
        else { return }

        jumpBackInContextualHintViewController.configure(
            anchor: headerView.titleLabel,
            withArrowDirection: .down,
            andDelegate: self,
            presentedUsing: { [weak self] in
                guard let self else { return }
                self.presentContextualHint(with: self.jumpBackInContextualHintViewController)
            },
            overlayState: overlayManager)
    }

    private func prepareSyncedTabContextualHint(onCell cell: SyncedTabCell) {
        guard syncTabContextualHintViewController.shouldPresentHint() else {
            syncTabContextualHintViewController.unconfigure()
            return
        }

        syncTabContextualHintViewController.configure(
            anchor: cell.getContextualHintAnchor(),
            withArrowDirection: .down,
            andDelegate: self,
            presentedUsing: { [weak self] in
                guard let self else { return }
                self.presentContextualHint(with: self.syncTabContextualHintViewController)
            },
            overlayState: overlayManager)
    }

    private var canContextHintBePresented: Bool {
        return presentedViewController == nil && homepageLens.homepageState.telemetryState.isZeroSearch
    }

    @objc
    private func presentContextualHint(with contextualHintViewController: ContextualHintViewController) {
        guard canContextHintBePresented else { return }
        contextualHintViewController.isPresenting = true
        present(contextualHintViewController, animated: true, completion: nil)
        UIAccessibility.post(notification: .layoutChanged, argument: contextualHintViewController)
    }

    // MARK: UIAdaptivePresentationControllerDelegate
    /// Prevents popovers from becoming modals on iPhone
    func adaptivePresentationStyle(
        for controller: UIPresentationController,
        traitCollection: UITraitCollection
    ) -> UIModalPresentationStyle {
        .none
    }

    // MARK: - UIGestureRecognizerDelegate

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer.view === view,
              let collectionView else {
            return true
        }

        let location = touch.location(in: collectionView)
        return collectionView.indexPathForItem(at: location) == nil
    }
}

/// Uses the window's horizontal safe area insets so the layout doesn't change while the homepage is
/// translated horizontally (FXIOS-17138).
private final class HomepageCollectionView: UICollectionView {
    override var safeAreaInsets: UIEdgeInsets {
        var insets = super.safeAreaInsets
        guard let window else { return insets }
        insets.left = window.safeAreaInsets.left
        insets.right = window.safeAreaInsets.right
        return insets
    }
}
