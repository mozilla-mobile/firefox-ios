// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import ToolbarKit
import UIKit

protocol URLBarViewProtocol {
    @MainActor
    var inOverlayMode: Bool { get }
    @MainActor
    func enterOverlayMode(_ locationText: String?, pasted: Bool, search: Bool)
    @MainActor
    func leaveOverlayMode(reason: URLBarLeaveOverlayModeReason, shouldCancelLoading cancel: Bool)
}

/// Describes the reason for leaving overlay mode.
enum URLBarLeaveOverlayModeReason {
    /// The user committed their edits.
    case finished

    /// The user aborted their edits.
    case cancelled
}

protocol AddressToolbarContainerDelegate: AnyObject {
    @MainActor
    func searchSuggestions(searchTerm: String)
    @MainActor
    func openBrowser(searchTerm: String)
    @MainActor
    func openSuggestions(searchTerm: String)
    @MainActor
    func configureContextualHint(for button: UIButton, with contextualHintType: String)
    @MainActor
    func addressToolbarDidHideEditingAccessoryButton()
    @MainActor
    func addressToolbarDidBeginEditing(searchTerm: String, shouldShowSuggestions: Bool)
    @MainActor
    func addressToolbarContainerAccessibilityActions() -> [UIAccessibilityCustomAction]?
    @MainActor
    func addressToolbarDidEnterOverlayMode(_ view: UIView)
    @MainActor
    func addressToolbar(_ view: UIView, didLeaveOverlayModeForReason: URLBarLeaveOverlayModeReason)
    @MainActor
    func addressToolbarDidBeginDragInteraction()
    @MainActor
    func addressToolbarDidTapSearchEngine(_ searchEngineView: UIView)
    @MainActor
    func contextMenu(for actionType: ToolbarActionConfiguration.ActionType) -> UIMenu?
}

final class AddressToolbarContainer: UIView,
                                     ThemeApplicable,
                                     TopBottomInterchangeable,
                                     AlphaDimmable,
                                     StoreSubscriber,
                                     AddressToolbarDelegate,
                                     Autocompletable,
                                     URLBarViewProtocol,
                                     FeatureFlaggable,
                                     PrivateModeUI {
    private enum UX {
        static let toolbarHorizontalPadding: CGFloat = 16
        static let toolbarIsEditingLeadingPadding: CGFloat = 0
        static let skeletonBarOffset: CGFloat = 8
        static let skeletonBarBottomPositionOffset: CGFloat = 4
        static let skeletonBarWidthOffset: CGFloat = 32
        static let addNewTabFadeAnimationDuration: TimeInterval = 0.2
        static let addNewTabPercentageAnimationThreshold: CGFloat = 0.3
        static let keyboardAccessoryViewOffset: CGFloat = 22
        static let accessoryViewGradientOffset: CGFloat = 74
    }

    private let toolbarHelper: ToolbarHelperInterface
    private var windowUUID: WindowUUID?
    private var profile: Profile?
    private var model: AddressToolbarContainerModel?
    private var state: ToolbarState?
    private(set) weak var delegate: AddressToolbarContainerDelegate?

    // FXIOS-10210 Temporary to support updating the Unified Search feature flag during runtime
    public var isUnifiedSearchEnabled = false {
        didSet {
            guard oldValue != isUnifiedSearchEnabled else { return }

            regularToolbar.isUnifiedSearchEnabled = isUnifiedSearchEnabled
        }
    }

    private var toolbar: BrowserAddressToolbar {
        return regularToolbar
    }

    private var searchTerm = ""
    private var shouldDisplayCompact = true
    private var isTransitioning = false {
        didSet {
            if isTransitioning {
                // Cancel any pending/in-progress animations related to the progress bar
                self.progressBar.setProgress(1, animated: false)
                self.progressBar.alpha = 0.0
            }
        }
    }

    weak var parent: UIStackView?
    var onContainerTap: (() -> Void)?
    private lazy var regularToolbar: RegularBrowserAddressToolbar = .build()
    private lazy var leftSkeletonAddressBar: RegularBrowserAddressToolbar = .build()
    private lazy var rightSkeletonAddressBar: RegularBrowserAddressToolbar = .build()
    private lazy var progressBar: GradientProgressBar = .build { bar in
        bar.clipsToBounds = true
    }
    private lazy var addNewTabView: AddressToolbarAddTabView = .build()
    private lazy var accessoryViewGradient = CAGradientLayer()

    private var addNewTabTrailingConstraint: NSLayoutConstraint?
    private var addNewTabLeadingConstraint: NSLayoutConstraint?
    private var addNewTabTopConstraint: NSLayoutConstraint?
    private var addNewTabBottomConstraint: NSLayoutConstraint?

    private var toolbarLeadingConstraint: NSLayoutConstraint?
    private var toolbarTrailingConstraint: NSLayoutConstraint?
    /// Provided by the iOS 27.1 API `UIView.layoutGuide(for: .bar(onEdge:extent:))`.
    private var systemTopBarLayoutGuide: UILayoutGuide?

    private var progressBarTopConstraint: NSLayoutConstraint?
    private var progressBarBottomConstraint: NSLayoutConstraint?

    /// View the progress bar is pinned below when the toolbar is at the top. `nil` pins it to the container itself.
    weak var progressBarAnchorView: UIView? {
        didSet {
            let position = state?.toolbarPosition ?? .top
            let activeConstraint = position == .top ? progressBarTopConstraint : progressBarBottomConstraint
            guard oldValue !== progressBarAnchorView || activeConstraint?.isActive != true else { return }

            updateProgressBarPosition(position)
        }
    }

    private func calculateToolbarTrailingSpace() -> CGFloat {
        // Expanded iPhone Duo gives plenty of space.
        if traitCollection.duoExpanded, systemTopBarLayoutGuide != nil {
            return 0
        }
        if shouldDisplayCompact {
            return UX.toolbarHorizontalPadding
        }
        if traitCollection.verticalSizeClass == .regular && traitCollection.horizontalSizeClass == .regular {
            return UX.toolbarHorizontalPadding
        }
        // Use no extra padding in compact height, safe area insets provide spacing.
        return 0
    }

    private func calculateToolbarLeadingSpace(isEditing: Bool, toolbarLayoutStyle: ToolbarLayoutStyle) -> CGFloat {
        // Expanded iPhone Duo gives plenty of space.
        if traitCollection.duoExpanded, systemTopBarLayoutGuide != nil {
            return 0
        }
        if shouldDisplayCompact {
            return UX.toolbarHorizontalPadding
        }

        // Use no extra padding in compact height, safe area insets provide spacing.
        if traitCollection.verticalSizeClass == .regular && traitCollection.horizontalSizeClass == .regular {
            return UX.toolbarHorizontalPadding
        }
        return 0
    }

    /// Overlay mode is the state where the lock/reader icons are hidden, the home panels are shown,
    /// and the Cancel button is visible (allowing the user to leave overlay mode).
    var inOverlayMode = false

    init(toolbarHelper: ToolbarHelperInterface = ToolbarHelper()) {
        self.toolbarHelper = toolbarHelper
        super.init(frame: .zero)

        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) { (self: Self, _) in
                self.updateSkeletonAddressBarsFixedHorizontalSafeAreaInsets()
            }
        }
        #endif
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        // TODO: FXIOS-13097 This is a work around until we can leverage isolated deinits
        guard Thread.isMainThread else {
            DefaultLogger.shared.log(
                "AddressToolbarContainer was not deallocated on the main thread. Redux was not cleaned up.",
                level: .fatal,
                category: .lifecycle
            )
            assertionFailure("The view was not deallocated on the main thread. Redux was not cleaned up.")
            return
        }

        MainActor.assumeIsolated {
            unsubscribeFromRedux()
        }
    }

    func configure(
        windowUUID: WindowUUID,
        profile: Profile,
        searchEnginesManager: SearchEnginesManagerProvider,
        delegate: AddressToolbarContainerDelegate,
        isUnifiedSearchEnabled: Bool,
        isBottomSearchBar: Bool
    ) {
        self.windowUUID = windowUUID
        self.profile = profile
        self.delegate = delegate
        self.isUnifiedSearchEnabled = isUnifiedSearchEnabled
        setupLayout(isBottomSearchBar: isBottomSearchBar)
        subscribeToRedux()
    }

    func locationCapsuleFrame(in view: UIView) -> CGRect? {
        guard toolbar.isDescendant(of: view) else { return nil }
        return toolbar.locationCapsuleFrame(in: view)
    }

    func updateProgressBar(progress: Double) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            progressBar.alpha = 1
            progressBar.isHidden = false
            progressBar.setProgress(Float(progress), animated: !isTransitioning)
        }
    }

    func hideProgressBar() {
        progressBar.isHidden = true
        progressBar.setProgress(0, animated: false)
    }

    func hideSkeletonBars() {
        if !leftSkeletonAddressBar.isHidden || !rightSkeletonAddressBar.isHidden {
            configureSkeletonAddressBars(previousTab: nil, forwardTab: nil)
        }

        leftSkeletonAddressBar.isHidden = true
        rightSkeletonAddressBar.isHidden = true
    }

    func offsetForKeyboardAccessory(hasAccessoryView: Bool) -> CGFloat {
        guard #available(iOS 26.0, *), let windowUUID else { return 0 }

        let isEditingAddress = state?.addressToolbar.isEditing == true
        let isAccessoryViewVisible = state?.isAccessoryViewVisible ?? false
        let isBottomToolbar = state?.toolbarPosition == .bottom
        let shouldAdjustForAccessory = hasAccessoryView &&
                                       !isEditingAddress &&
                                       isBottomToolbar

        let accessoryViewOffset = shouldAdjustForAccessory ? UX.keyboardAccessoryViewOffset : 0

        /// We want to check here if the keyboard accessory view state has changed
        /// To avoid spamming redux actions.
        guard hasAccessoryView != isAccessoryViewVisible else { return accessoryViewOffset }
        // Dispatch action to change address bar to minimized state
        store.dispatch(ToolbarModernAction.accessoryViewVisibilityChanged(isVisible: hasAccessoryView),
                       forWindowUUID: windowUUID)

        return accessoryViewOffset
    }

    func updateSkeletonAddressBarsVisibility(tabManager: TabManager) {
        let isToolbarAtBottom = state?.toolbarPosition == .bottom
        guard let selectedTab = tabManager.selectedTab, isToolbarAtBottom else {
            hideSkeletonBars()
            return
        }

        if leftSkeletonAddressBar.superview == nil {
            applyBottomLayoutConstraints()
            setupSkeletonAddressBarsLayout(isBottomSearchBar: true)
        }

        let tabs = selectedTab.isPrivate ? tabManager.privateTabs : tabManager.normalTabs
        guard let index = tabs.firstIndex(where: { $0 === selectedTab }) else { return }

        let previousTab = tabs[safe: index-1]
        let forwardTab = tabs[safe: index+1]

        configureSkeletonAddressBars(previousTab: previousTab, forwardTab: forwardTab)
        leftSkeletonAddressBar.isHidden = previousTab == nil
        rightSkeletonAddressBar.isHidden = forwardTab == nil
    }

    private func applyBottomLayoutConstraints() {
        insertSubview(leftSkeletonAddressBar, aboveSubview: toolbar)
        insertSubview(rightSkeletonAddressBar, aboveSubview: toolbar)

        toolbarLeadingConstraint?.isActive = false
        toolbarTrailingConstraint?.isActive = false

        toolbarLeadingConstraint = toolbar.leadingAnchor.constraint(equalTo: leftSkeletonAddressBar.trailingAnchor)
        toolbarTrailingConstraint = toolbar.trailingAnchor.constraint(equalTo: rightSkeletonAddressBar.leadingAnchor)

        toolbarLeadingConstraint?.isActive = true
        toolbarTrailingConstraint?.isActive = true
    }

    /// Keeps the top address toolbar clear of Duo's status area using the system bar layout guide.
    /// Removes extra horizontal padding when the guide already provides the required spacing.
    func updateSystemTopBarLayoutGuide(_ guide: UILayoutGuide?, isBottomSearchBar: Bool) {
        let shouldUpdateConstraints = systemTopBarLayoutGuide !== guide
            || toolbarLeadingConstraint?.isActive != true
            || toolbarTrailingConstraint?.isActive != true
        systemTopBarLayoutGuide = guide
        toolbar.alignsTrailingContentToEdge = guide != nil && traitCollection.duoExpanded
        if let model {
            toolbar.updateSpacing(
                leading: calculateToolbarLeadingSpace(isEditing: model.isEditing,
                                                      toolbarLayoutStyle: model.toolbarLayoutStyle),
                trailing: calculateToolbarTrailingSpace()
            )
        }

        guard shouldUpdateConstraints else { return }

        if isBottomSearchBar, toolbarHelper.isSwipingTabsEnabled {
            let needsSkeletonLayout = leftSkeletonAddressBar.superview == nil
            applyBottomLayoutConstraints()
            if needsSkeletonLayout {
                setupSkeletonAddressBarsLayout(isBottomSearchBar: true)
            }
        } else {
            applyTopLayoutConstraints()
        }
    }

    private func applyTopLayoutConstraints() {
        leftSkeletonAddressBar.removeFromSuperview()
        rightSkeletonAddressBar.removeFromSuperview()

        toolbarLeadingConstraint?.isActive = false
        toolbarTrailingConstraint?.isActive = false

        toolbarLeadingConstraint = toolbar.leadingAnchor.constraint(
            equalTo: systemTopBarLayoutGuide?.leadingAnchor ?? leadingAnchor
        )
        toolbarTrailingConstraint = toolbar.trailingAnchor.constraint(
            equalTo: systemTopBarLayoutGuide?.trailingAnchor ?? trailingAnchor
        )

        toolbarLeadingConstraint?.isActive = true
        toolbarTrailingConstraint?.isActive = true
    }

    override func becomeFirstResponder() -> Bool {
        super.becomeFirstResponder()
        return toolbar.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        super.resignFirstResponder()
        return toolbar.resignFirstResponder()
    }

    // MARK: - Redux

    func subscribeToRedux() {
        guard let windowUUID else { return }

        let action = ComponentAction(windowUUID: windowUUID,
                                     actionType: ComponentActionType.addComponent,
                                     component: .toolbar)
        store.dispatch(action)

        store.subscribe(self, transform: {
            $0.select({ appState in
                return AddressToolbarContainerLens(appState: appState, uuid: windowUUID)
            })
        })
    }

    func unsubscribeFromRedux() {
        guard let windowUUID else {
            store.unsubscribe(self)
            return
        }

        let action = ComponentAction(windowUUID: windowUUID,
                                     actionType: ComponentActionType.removeComponent,
                                     component: .toolbar)
        store.dispatch(action)
        store.unsubscribe(self)
    }

    func newState(state: AddressToolbarContainerLens) {
        let wasShowingAccessoryGradient = shouldShowAccessoryGradient(for: self.state)
        self.state = state.toolbarState
        updateModel(addressToolbarContainerLens: state)
        if shouldShowAccessoryGradient(for: self.state) != wasShowingAccessoryGradient {
            setNeedsLayout()
        }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        updateSkeletonAddressBarsFixedHorizontalSafeAreaInsets()
    }

    /// The skeleton bars sit off screen, where next to a vertical system bar (folded iPhone Duo) their own safe area
    /// insets differ from the ones they get once on screen, so in that case they use the container's insets instead.
    private func updateSkeletonAddressBarsFixedHorizontalSafeAreaInsets() {
        let insets = traitCollection.hasVerticalSystemBar ? safeAreaInsets : nil
        [leftSkeletonAddressBar, rightSkeletonAddressBar].forEach {
            $0.fixedHorizontalSafeAreaInsets = insets
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard #available(iOS 26.0, *) else { return }

        // Synchronize accessory gradient during rotation or resizing.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        accessoryViewGradient.frame = CGRect(width: bounds.width,
                                             height: bounds.height + UX.accessoryViewGradientOffset)
        accessoryViewGradient.opacity = shouldShowAccessoryGradient(for: state) ? 1 : 0
        CATransaction.commit()
    }

    private func shouldShowAccessoryGradient(for state: ToolbarState?) -> Bool {
        return state?.toolbarPosition == .bottom
            && state?.isAccessoryViewVisible == true
            && state?.addressToolbar.isEditing == false
    }

    // MARK: - AlphaDimmable
    func updateAlphaForSubviews(_ alpha: CGFloat) {
        let isReaderModeActive = state?.addressToolbar.readerModeState == .active
        if isReaderModeActive {
            // when the user scrolls the webpage the address toolbar gets hidden by changing its alpha
            regularToolbar.alpha = alpha
        }

        let isMinimizedAddressBar = alpha.isZero
        updateSkeletonAddressBarsAlpha(forMinimizedAddressBar: isMinimizedAddressBar)
    }

    private func updateModel(addressToolbarContainerLens: AddressToolbarContainerLens) {
        guard let windowUUID, let profile else { return }
        let toolbarState = addressToolbarContainerLens.toolbarState
        let newModel = AddressToolbarContainerModel(state: toolbarState,
                                                    addressToolbarContainerLens: addressToolbarContainerLens,
                                                    profile: profile,
                                                    longPressMenuProvider: { [weak self] actionType in
                                                        self?.delegate?.contextMenu(for: actionType)
                                                    },
                                                    windowUUID: windowUUID)

        shouldDisplayCompact = newModel.shouldDisplayCompact

        guard self.model != newModel else { return }
        updateSkeletonAddressBarsAlpha(forMinimizedAddressBar: newModel.isAddressBarMinimized)
        // in case we are in edit mode but overlay is not active yet we have to activate it
        // so that `inOverlayMode` is set to true so we avoid getting stuck in overlay mode
        // Redux already has isEditing == true here, so we only sync the local flag/UI to avoid
        // re-dispatch didStartEditingUrl, which can race with an in-flight cancelEdit.
        if newModel.isEditing, !inOverlayMode {
            inOverlayMode = true
            delegate?.addressToolbarDidEnterOverlayMode(self)
        }
        updateProgressBarPosition(toolbarState.toolbarPosition)
        // When frame is zero it means the toolbar hasn't appeared on screen yet for the first time
        // so to prevent a flashy animation on start disable the animation.
        let shouldAnimate = newModel.shouldAnimate && frame != .zero
        regularToolbar.configure(
            config: newModel.addressToolbarConfig,
            toolbarPosition: toolbarState.toolbarPosition,
            toolbarDelegate: self,
            leadingSpace: calculateToolbarLeadingSpace(isEditing: newModel.isEditing,
                                                       toolbarLayoutStyle: newModel.toolbarLayoutStyle),
            trailingSpace: calculateToolbarTrailingSpace(),
            isUnifiedSearchEnabled: isUnifiedSearchEnabled,
            animated: shouldAnimate)

        let addressBarVerticalPaddings = newModel.addressToolbarConfig.uxConfiguration
            .locationViewVerticalPaddings(addressBarPosition: toolbarState.toolbarPosition)
        addNewTabTopConstraint?.constant = addressBarVerticalPaddings.top
        addNewTabBottomConstraint?.constant = -addressBarVerticalPaddings.bottom
        addNewTabView.configure(newModel.addressToolbarConfig.uxConfiguration)

        // Replace the old model after we are done using it for comparison
        // All functionality that depends on the new model should come after this
        self.model = newModel

        self.maximumContentSizeCategory = .extraExtraExtraLarge
    }

    private func configureSkeletonAddressBars(previousTab: Tab?, forwardTab: Tab?) {
        guard let model else { return }
        leftSkeletonAddressBar.configureNonInteractive(
            config: model.getSkeletonAddressBarConfiguration(for: previousTab),
            leadingSpace: UX.skeletonBarOffset,
            trailingSpace: -UX.skeletonBarOffset
        )
        rightSkeletonAddressBar.configureNonInteractive(
            config: model.getSkeletonAddressBarConfiguration(for: forwardTab),
            leadingSpace: -UX.skeletonBarOffset,
            trailingSpace: UX.skeletonBarOffset
        )
        leftSkeletonAddressBar.accessibilityIdentifier = AccessibilityIdentifiers.Browser.AddressToolbar.leadingSkeleton
        rightSkeletonAddressBar.accessibilityIdentifier = AccessibilityIdentifiers.Browser.AddressToolbar.trailingSkeleton
    }

    private func updateSkeletonAddressBarsAlpha(forMinimizedAddressBar: Bool) {
        guard toolbarHelper.isSwipingTabsEnabled else { return }

        let alpha: CGFloat = forMinimizedAddressBar ? 0 : 1
        leftSkeletonAddressBar.alpha = alpha
        rightSkeletonAddressBar.alpha = alpha
    }

    private func setupLayout(isBottomSearchBar: Bool) {
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(onContainerTapped))
        addGestureRecognizer(tapGesture)

        addSubview(progressBar)
        setupAccessoryViewGradient()

        NSLayoutConstraint.activate([
            progressBar.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
        ])

        setupToolbarConstraints(isBottomSearchBar: isBottomSearchBar)
        setupSkeletonAddressBarsLayout(isBottomSearchBar: isBottomSearchBar)

        addSubview(addNewTabView)
        addNewTabLeadingConstraint = addNewTabView.leadingAnchor.constraint(equalTo: trailingAnchor)
        addNewTabTrailingConstraint = addNewTabView.trailingAnchor.constraint(equalTo: trailingAnchor)
        addNewTabTopConstraint = addNewTabView.topAnchor.constraint(equalTo: topAnchor)
        addNewTabBottomConstraint = addNewTabView.bottomAnchor.constraint(equalTo: bottomAnchor)

        addNewTabTrailingConstraint?.isActive = true
        addNewTabTopConstraint?.isActive = true
        addNewTabBottomConstraint?.isActive = true
        addNewTabLeadingConstraint?.isActive = true
    }

    private func setupToolbarConstraints(isBottomSearchBar: Bool) {
        addSubview(toolbar)
        if toolbarHelper.isSwipingTabsEnabled && isBottomSearchBar {
            applyBottomLayoutConstraints()
        } else {
            applyTopLayoutConstraints()
        }

        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: topAnchor),
            toolbar.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    private func setupSkeletonAddressBarsLayout(isBottomSearchBar: Bool) {
        guard toolbarHelper.isSwipingTabsEnabled, isBottomSearchBar else { return }

        // The active toolbar determines height before the placeholders are configured.
        NSLayoutConstraint.activate([
            leftSkeletonAddressBar.topAnchor.constraint(equalTo: topAnchor),
            leftSkeletonAddressBar.trailingAnchor.constraint(equalTo: leadingAnchor),
            leftSkeletonAddressBar.bottomAnchor.constraint(equalTo: bottomAnchor).priority(.defaultHigh),
            leftSkeletonAddressBar.widthAnchor.constraint(equalTo: widthAnchor, constant: -UX.skeletonBarWidthOffset),

            rightSkeletonAddressBar.topAnchor.constraint(equalTo: topAnchor),
            rightSkeletonAddressBar.leadingAnchor.constraint(equalTo: trailingAnchor),
            rightSkeletonAddressBar.bottomAnchor.constraint(equalTo: bottomAnchor).priority(.defaultHigh),
            rightSkeletonAddressBar.widthAnchor.constraint(equalTo: widthAnchor, constant: -UX.skeletonBarWidthOffset)
        ])
    }

    private func updateProgressBarPosition(_ position: AddressToolbarPosition) {
        progressBarTopConstraint?.isActive = false
        progressBarBottomConstraint?.isActive = false

        switch position {
        case .top:
            if let progressBarAnchorView {
                progressBarTopConstraint = progressBar.topAnchor.constraint(equalTo: progressBarAnchorView.bottomAnchor)
            } else {
                progressBarTopConstraint = progressBar.topAnchor.constraint(lessThanOrEqualTo: bottomAnchor)
            }
            progressBarTopConstraint?.isActive = true
        case .bottom:
            progressBarBottomConstraint = progressBar.bottomAnchor.constraint(lessThanOrEqualTo: topAnchor)
            progressBarBottomConstraint?.isActive = true
        }
    }

    private func setupAccessoryViewGradient() {
        guard #available(iOS 26.0, *) else { return }
        accessoryViewGradient.opacity = 0
        accessoryViewGradient.startPoint = CGPoint(x: 0.5, y: 0)
        accessoryViewGradient.endPoint = CGPoint(x: 0.5, y: 1)
        layer.insertSublayer(accessoryViewGradient, at: 0)
    }

    func applyTransform(_ transform: CGAffineTransform, shouldAddNewTab: Bool) {
        regularToolbar.transform = transform
        leftSkeletonAddressBar.transform = transform
        rightSkeletonAddressBar.transform = transform
        if shouldAddNewTab {
            let percentageTransform = abs(transform.tx) / bounds.width
            UIView.animate(withDuration: UX.addNewTabFadeAnimationDuration) {
                self.addNewTabView.showHideAddTabIcon(shouldShow:
                                                        percentageTransform > UX.addNewTabPercentageAnimationThreshold)
                self.addNewTabTrailingConstraint?.constant =
                percentageTransform > UX.addNewTabPercentageAnimationThreshold ?
                    -UX.toolbarHorizontalPadding : 0.0
                self.layoutIfNeeded()
            }
            let isRTL = UIView.userInterfaceLayoutDirection(for: semanticContentAttribute) == .rightToLeft
            addNewTabLeadingConstraint?.constant = isRTL ? -transform.tx : transform.tx
        // if the add new tab was modified but we are not adding a new tab then restore it.
        } else if addNewTabLeadingConstraint?.constant != 0 {
            addNewTabLeadingConstraint?.constant = 0
            addNewTabTrailingConstraint?.constant = 0
            addNewTabView.showHideAddTabIcon(shouldShow: false)
        }
    }

    // MARK: - ThemeApplicable
    func applyTheme(theme: Theme) {
        regularToolbar.applyTheme(theme: theme)
        if toolbarHelper.isSwipingTabsEnabled {
            leftSkeletonAddressBar.applyTheme(theme: theme)
            rightSkeletonAddressBar.applyTheme(theme: theme)
            addNewTabView.applyTheme(theme: theme)
        }
        applyProgressBarTheme(isPrivateMode: model?.isPrivateMode ?? false, theme: theme)

        guard #available(iOS 26.0, *) else { return }
        accessoryViewGradient.colors = [
            theme.colors.layer3.withAlphaComponent(0).cgColor,
            theme.colors.layer3.cgColor
        ]
    }

    // MARK: - GestureRecognizer
    @objc
    private func onContainerTapped() {
        onContainerTap?()
    }

    // MARK: - AddressToolbarDelegate
    /// Called every time the text in the address bar changes while editing.
    ///
    /// Redux is only notified when the state can actually change, not on every keystroke:
    /// - On the first edit of an editing session (`didStartTyping` is still false), even if the emptiness of the
    ///   text didn't change (e.g. typing over the selected URL). This stops the text from being overwritten from
    ///   state. `didStartEditingUrl` and `cancelEdit` reset it.
    /// - When the text goes from empty to non-empty or the reverse, to keep `isEmptySearch` in sync.
    ///
    /// The new search term is always stored locally and forwarded to the delegate to update the suggestions.
    func searchSuggestions(searchTerm: String) {
        if let windowUUID, shouldNotifySearchTermChange(searchTerm) {
            store.dispatch(ToolbarModernAction.searchTermDidChange(isEmpty: searchTerm.isEmpty),
                           forWindowUUID: windowUUID)
        }
        self.searchTerm = searchTerm
        delegate?.searchSuggestions(searchTerm: searchTerm)
    }

    /// Whether the new `searchTerm` requires a `searchTermDidChange` dispatch, so we don't dispatch on every keystroke.
    /// - Returns: `true` if this is the first edit of the editing session or the text flipped between empty and non-empty.
    /// `false` if there is no toolbar state for the window or nothing in the state would change.
    private func shouldNotifySearchTermChange(_ searchTerm: String) -> Bool {
        guard let addressState = state?.addressToolbar else { return false }

        let hasNotStartedTyping = !addressState.didStartTyping
        let didEmptinessChange = searchTerm.isEmpty != addressState.isEmptySearch
        return hasNotStartedTyping || didEmptinessChange
    }

    func didClearSearch() {
        searchTerm = ""
        delegate?.searchSuggestions(searchTerm: "")

        guard let windowUUID else { return }

        let action = ToolbarMiddlewareAction(windowUUID: windowUUID,
                                             actionType: ToolbarMiddlewareActionType.didClearSearch)
        store.dispatch(action)
    }

    func openBrowser(searchTerm: String) {
        delegate?.openBrowser(searchTerm: searchTerm)
    }

    func addressToolbarDidTapSearchEngine(_ searchEngineView: UIView) {
        delegate?.addressToolbarDidTapSearchEngine(searchEngineView)
    }

    func addressToolbarDidBeginEditing(searchTerm: String, shouldShowSuggestions: Bool) {
        let locationText = shouldShowSuggestions ? searchTerm : nil
        enterOverlayMode(locationText, pasted: false, search: false)

        // We want to show suggestions if we turn on the trending searches or recent searches
        // which displays the zero search state. Only if not in private mode.
        let isTrendingSearchEnabled = featureFlagsProvider.isEnabled(.trendingSearches)
        let isRecentSearchEnabled = featureFlagsProvider.isEnabled(.recentSearches)
        let isRecentOrTrendingSearchEnabled = isTrendingSearchEnabled || isRecentSearchEnabled
        let isPrivateMode = model?.isPrivateMode ?? false
        let isZeroSearchEnabled = isRecentOrTrendingSearchEnabled && !isPrivateMode

        if shouldShowSuggestions || isZeroSearchEnabled {
            // This runs inside the text field's `becomeFirstResponder` frame, during the keyboard bring-up.
            // Presenting the suggestions (which may build the search controller) is deferred by one runloop.
            DispatchQueue.main.async { [weak self] in
                guard let self, inOverlayMode, state?.addressToolbar.didStartTyping != true else { return }
                delegate?.openSuggestions(searchTerm: locationText ?? "")
            }
        }
    }

    func addressToolbarAccessibilityActions() -> [UIAccessibilityCustomAction]? {
        delegate?.addressToolbarContainerAccessibilityActions()
    }

    func addressToolbarDidHideEditingAccessoryButton(_ addressToolbar: BrowserAddressToolbar) {
        guard addressToolbar === toolbar else { return }
        delegate?.addressToolbarDidHideEditingAccessoryButton()
    }

    func configureContextualHint(
        _ addressToolbar: BrowserAddressToolbar,
        for button: UIButton,
        with contextualHintType: String
    ) {
        guard addressToolbar == toolbar, let toolbarState = state else { return }

        if contextualHintType == ContextualHintType.navigation.rawValue && !toolbarState.canShowNavigationHint { return }

        delegate?.configureContextualHint(for: button, with: contextualHintType)
    }

    func addressToolbarDidProvideItemsForDragInteraction() {
        guard let windowUUID else { return }

        let action = ToolbarMiddlewareAction(windowUUID: windowUUID,
                                             actionType: ToolbarMiddlewareActionType.didStartDragInteraction)
        store.dispatch(action)
    }

    func addressToolbarDidBeginDragInteraction() {
        delegate?.addressToolbarDidBeginDragInteraction()
    }

    func addressToolbarNeedsSearchReset() {
        delegate?.searchSuggestions(searchTerm: "")
    }

    // MARK: - Autocompletable
    func setAutocompleteSuggestion(_ suggestion: String?) {
        toolbar.setAutocompleteSuggestion(suggestion)
    }

    func performAfterContextMenuDismissal(_ action: @escaping () -> Void) {
        toolbar.performAfterContextMenuDismissal(action)
    }

    // MARK: - Overlay Mode
    func enterOverlayMode(_ locationText: String?, pasted: Bool, search: Bool) {
        guard let windowUUID else { return }

        inOverlayMode = true
        delegate?.addressToolbarDidEnterOverlayMode(self)

        if pasted {
            store.dispatch(ToolbarModernAction.searchTermDidSet(searchTerm: locationText), forWindowUUID: windowUUID)

            delegate?.openSuggestions(searchTerm: locationText ?? "")
        } else {
            store.dispatch(ToolbarModernAction.didStartEditingUrl(searchTerm: locationText), forWindowUUID: windowUUID)
        }
    }

    func leaveOverlayMode(reason: URLBarLeaveOverlayModeReason, shouldCancelLoading cancel: Bool) {
        guard let windowUUID, let toolbarState = state else { return }

        _ = toolbar.resignFirstResponder()
        inOverlayMode = false
        delegate?.addressToolbar(self, didLeaveOverlayModeForReason: reason)

        if toolbarState.addressToolbar.isEditing {
            store.dispatch(ToolbarModernAction.cancelEdit(url: nil), forWindowUUID: windowUUID)
        }
    }

    private func applyProgressBarTheme(isPrivateMode: Bool, theme: Theme) {
        if theme.isNova,
           let startColor = theme.colors.gradientAccent.colors.first,
           let endColor = theme.colors.gradientAccent.colors.last {
            progressBar.setGradientColors(startColor: startColor, middleColor: nil, endColor: endColor)
            return
        }

        let gradientStartColor = isPrivateMode ? theme.colors.borderAccentPrivate : theme.colors.borderAccent
        let gradientMiddleColor = isPrivateMode ? nil : theme.colors.iconAccentPink
        let gradientEndColor = isPrivateMode ? theme.colors.borderAccentPrivate : theme.colors.iconAccentYellow

        progressBar.setGradientColors(
            startColor: gradientStartColor,
            middleColor: gradientMiddleColor,
            endColor: gradientEndColor
        )
    }

    // MARK: - PrivateModeUI
    func applyUIMode(isPrivate: Bool, theme: Theme) {
        applyProgressBarTheme(isPrivateMode: isPrivate, theme: theme)
    }

    // MARK: - Key Command Utilities

    override var keyCommands: [UIKeyCommand]? {
        let defaultCommands: [UIKeyCommand]? = super.keyCommands
        guard UIDevice.current.userInterfaceIdiom == .pad else { return defaultCommands }

        return (defaultCommands ?? []) + [
            UIKeyCommand(
                action: #selector(escapeKeyCommand),
                input: UIKeyCommand.inputEscape,
                modifierFlags: []
            )
        ]
    }

    @objc
    private func escapeKeyCommand() {
        guard let windowUUID else { return }
        guard state?.addressToolbar.isEditing ?? false else { return }

        store.dispatch(ToolbarMiddlewareAction(
            buttonType: .cancelEdit,
            gestureType: .tap,
            windowUUID: windowUUID,
            actionType: ToolbarMiddlewareActionType.didTapButton
        ))
    }
}
