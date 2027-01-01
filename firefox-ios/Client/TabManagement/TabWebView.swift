// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import GameController
import Shared
import WebKit

import class Storage.CertStore

protocol TabWebViewDelegate: AnyObject {
    @MainActor
    func tabWebView(_ tabWebView: TabWebView, didSelectFindInPageForSelection selection: String)
    @MainActor
    func tabWebViewSearchWithFirefox(
        _ tabWebViewSearchWithFirefox: TabWebView,
        didSelectSearchWithFirefoxForSelection selection: String
    )
    @MainActor
    func tabWebViewShouldShowAccessoryView(_ tabWebView: TabWebView) -> Bool
    @MainActor
    func tabWebViewShouldShowSelectionMenuItems(_ tabWebView: TabWebView) -> Bool
}

class TabWebView: WKWebView, MenuHelperWebViewInterface, ThemeApplicable, Notifiable {
    lazy var accessoryView: AccessoryViewProvider = .build(nil, {
        AccessoryViewProvider(windowUUID: self.windowUUID)
    })
    private var logger: Logger = DefaultLogger.shared
    private weak var delegate: TabWebViewDelegate?
    private let selectionMenuHelper: MenuHelper = DefaultMenuHelper(
        webViewModel: MenuHelperWebViewModel(searchTitle: .MenuHelperSearchWithFirefox,
                                             findInPageTitle: .MenuHelperFindInPage),
        loginModel: nil,
        urlBarModel: nil
    )
    let windowUUID: WindowUUID
    private var pullRefresh: PullRefreshView?
    private var theme: Theme?
    private var uiTestLeakView: UIView? // Used for automation
    private var certStore: CertStore
    private let inputViewsReloadDebouncer = MainActorDebouncer(delay: 0.1)
    var notificationCenter: any NotificationProtocol

    deinit {
        // TODO: FXIOS-13097 This is a work around until we can leverage isolated deinits
        guard Thread.isMainThread else {
            assertionFailure("TabWebView not deallocated on the main thread.")
            return
        }

        MainActor.assumeIsolated {
            // Note: this has no effect in production. This view is only
            // created during automation testing as a sentinel UI element.
            uiTestLeakView?.removeFromSuperview()
        }
    }

    override var hasOnlySecureContent: Bool {
        // TODO: - FXIOS-11721 Understand how it should be showed the lock icon for a local PDF
        // When PDF is shown we display the online URL for a local PDF so secure content should be true
        if let url, url.isFileURL, url.lastPathComponent.hasSuffix(".pdf") {
            return true
        }

        guard let url, let origin = CertStore.origin(for: url) else {
            return super.hasOnlySecureContent
        }

        return super.hasOnlySecureContent && !certStore.hasCertificate(forOrigin: origin)
    }

    override var inputAccessoryView: UIView? {
        guard delegate?.tabWebViewShouldShowAccessoryView(self) ?? true else { return nil }
        // Workaround to avoid crash: https://mozilla.sentry.io/issues/3081569597/?project=6176941
        // For iPads with hardware keyboard we remove our custom `AccessoryView` as a temporary solution.
        if shouldSuppressAccessoryViewOniPad { return nil }
        guard accessoryView.hasContent else { return nil }

        return accessoryView
    }

    /// The logins script clears the accessory view right before setting a new item, and the keyboard ignores
    /// a second reload that comes that quickly, so back to back changes are merged into one reload.
    private func scheduleInputViewsReload() {
        inputViewsReloadDebouncer.call { [weak self] in
            guard let self else { return }
            // While typing, WebKit's content view is the first responder, so reloading the web view itself is ignored.
            let responder = scrollView.subviews.first { $0.isFirstResponder } ?? self
            responder.reloadInputViews()
        }
    }

    private var shouldSuppressAccessoryViewOniPad: Bool {
        guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad else { return false }
        return GCKeyboard.coalesced != nil
    }

    func configure(delegate: TabWebViewDelegate,
                   navigationDelegate: WKNavigationDelegate?) {
        self.delegate = delegate
        self.navigationDelegate = navigationDelegate

        accessoryView.contentAvailabilityChanged = { [weak self] in
            self?.scheduleInputViewsReload()
        }

        accessoryView.previousClosure = { [weak self] in
            guard let self else { return }
            FormAutofillHelper.focusPreviousInputField(tabWebView: self,
                                                       logger: self.logger)
        }

        accessoryView.nextClosure = { [weak self] in
            guard let self else { return }
            FormAutofillHelper.focusNextInputField(tabWebView: self,
                                                   logger: self.logger)
        }

        accessoryView.doneClosure = { [weak self] in
            guard let self else { return }
            FormAutofillHelper.blurActiveElement(tabWebView: self, logger: self.logger)
            self.endEditing(true)
        }
    }

    init(
        frame: CGRect,
        configuration: WKWebViewConfiguration,
        windowUUID: WindowUUID,
        certStore: CertStore,
        notificationCenter: NotificationProtocol = NotificationCenter.default
    ) {
        self.windowUUID = windowUUID
        self.certStore = certStore
        self.notificationCenter = notificationCenter
        super.init(frame: frame, configuration: configuration)
        observeHardwareKeyboardChanges()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    #if compiler(>=6.4)
    // One-way opt-in: WebKit exposes no reset to automatic obscured insets after an explicit value.
    // Keep updating insets after the vertical bar disappears.
    private var usesVerticalBarInsets = false
    private var underPageBackgroundObservation: NSKeyValueObservation?
    /// Paints the page background under a horizontal obscured inset (the folded iPhone Duo's vertical bar).
    /// Since iOS 27.3 WebKit covers that inset with its own color extension view filled with the system
    /// background, so this view is kept above it.
    private let obscuredEdgeBackgroundView: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }()

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        // Recalculate WebKit's obscured region during layout after the safe area changes.
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if #available(iOS 27.1, *) {
            updateVerticalBarInsets()
        }
    }

    @available(iOS 27.1, *)
    private func updateVerticalBarInsets() {
        if !usesVerticalBarInsets {
            guard !traitCollection.duoExpanded,
                  traitCollection.verticalBarEdge != .unspecified else { return }
            usesVerticalBarInsets = true
            scrollView.contentInsetAdjustmentBehavior = .always
            // WebKit needs an opaque web view to paint the page background into the vertical bar.
            isOpaque = true
            underPageBackgroundColor = nil
            addSubview(obscuredEdgeBackgroundView)
            underPageBackgroundObservation = observe(
                \.underPageBackgroundColor, options: [.initial, .new]
            ) { [weak self] _, _ in
                ensureMainThread {
                    guard let self else { return }
                    self.obscuredEdgeBackgroundView.backgroundColor = self.underPageBackgroundColor
                }
            }
        }

        var obscuredInsets = safeAreaInsets
        if let window, window.traitCollection.verticalBarEdge != .unspecified {
            // Translating the web view (e.g. during the tab swipe) changes its own horizontal safe area insets,
            // so use the window's, which match at rest, to keep the layout viewport from resizing.
            obscuredInsets.left = window.safeAreaInsets.left
            obscuredInsets.right = window.safeAreaInsets.right
        }
        if traitCollection.duoExpanded {
            // Expanded mode handles the bottom safe area outside the web view's obscured region.
            obscuredInsets.bottom = 0
        }
        updateObscuredEdgeBackgroundFrame(for: obscuredInsets)
        guard obscuredContentInsets != obscuredInsets else { return }
        // iOS 26+: these insets mark edges covered by native UI in the web view's coordinates.
        // WebKit shrinks the layout viewport and adjusts fixed/sticky elements around that UI.
        //
        // dev note: CSS 100vw can still include the vertical bar's width and overflow the unobscured viewport.
        // Most likely a WKWebView viewport-sizing issue specifically on Duo.
        obscuredContentInsets = obscuredInsets
    }

    private func updateObscuredEdgeBackgroundFrame(for obscuredInsets: UIEdgeInsets) {
        var frame = bounds
        if obscuredInsets.left > 0 {
            frame.size.width = obscuredInsets.left
        } else {
            frame.origin.x = bounds.maxX - obscuredInsets.right
            frame.size.width = obscuredInsets.right
        }
        obscuredEdgeBackgroundView.frame = frame
        // WebKit can add its color extension views after this view.
        bringSubviewToFront(obscuredEdgeBackgroundView)
    }
    #endif

    func removeAllUserScripts() {
        configuration.userContentController.removeAllUserScripts()
        configuration.userContentController.removeAllScriptMessageHandlers()
    }

    // WebKit builds the text selection menu from the webView itself,
    // so the selection items need to be inserted here instead of from the appDelegate.
    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard delegate?.tabWebViewShouldShowSelectionMenuItems(self) ?? true else { return }
        selectionMenuHelper.buildMenu(with: builder)
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == MenuHelperWebViewModel.selectorSearchWith || action == MenuHelperWebViewModel.selectorFindInPage {
            return delegate?.tabWebViewShouldShowSelectionMenuItems(self) ?? true
        }
        return super.canPerformAction(action, withSender: sender)
    }

    func menuHelperFindInPage() {
        ensureMainThread {
            self.evaluateJavascriptInDefaultContentWorld("getSelection().toString()") { result, _ in
                let selection = result as? String ?? ""
                self.delegate?.tabWebView(self, didSelectFindInPageForSelection: selection)
            }
        }
    }

    func menuHelperSearchWith() {
        ensureMainThread {
            self.evaluateJavascriptInDefaultContentWorld("getSelection().toString()") { result, _ in
                let selection = result as? String ?? ""
                self.delegate?.tabWebViewSearchWithFirefox(self, didSelectSearchWithFirefoxForSelection: selection)
            }
        }
    }

    // swiftlint:disable unneeded_override
#if compiler(>=6)
    override func evaluateJavaScript(
        _ javaScriptString: String,
        completionHandler: (
            @MainActor (Any?, (any Error)?) -> Void
        )? = nil
    ) {
        super.evaluateJavaScript(javaScriptString, completionHandler: completionHandler)
    }
#else
    /// Override evaluateJavascript - should not be called directly on TabWebViews any longer
    /// We should only be calling evaluateJavascriptInDefaultContentWorld in the future
    @available(*,
                unavailable,
                message: "Do not call evaluateJavaScript directly on TabWebViews, should only be called on super class")
    override func evaluateJavaScript(_ javaScriptString: String, completionHandler: ((Any?, Error?) -> Void)? = nil) {
        super.evaluateJavaScript(javaScriptString, completionHandler: completionHandler)
    }
#endif
    // swiftlint:enable unneeded_override

    // MARK: - PullRefresh

    func addPullRefresh(onReload: @escaping () -> Void) {
        guard !scrollView.isZooming else { return }
        guard pullRefresh == nil else {
            pullRefresh?.startObservingContentScroll()
            return
        }
        let refresh = PullRefreshView(parentScrollView: scrollView,
                                      isPortraitOrientation: UIWindow.isPortrait) {
            onReload()
        }
        scrollView.addSubview(refresh)
        refresh.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            refresh.leadingAnchor.constraint(equalTo: leadingAnchor),
            refresh.trailingAnchor.constraint(equalTo: trailingAnchor),
            refresh.bottomAnchor.constraint(equalTo: scrollView.topAnchor),
            refresh.heightAnchor.constraint(equalTo: scrollView.heightAnchor),
            refresh.widthAnchor.constraint(equalTo: scrollView.widthAnchor)
        ])

        refresh.startObservingContentScroll()
        pullRefresh = refresh
        guard let theme else { return }
        refresh.applyTheme(theme: theme)
    }

    func removePullRefresh() {
        pullRefresh?.stopObservingContentScroll()
        pullRefresh?.removeFromSuperview()
        pullRefresh = nil
    }

    func setPullRefreshVisibility(isVisible: Bool) {
        pullRefresh?.isHidden = !isVisible
    }

    // MARK: - Notifiable
    func handleNotifications(_ notification: Notification) {
        switch notification.name {
        case .GCKeyboardDidConnect, .GCKeyboardDidDisconnect:
            ensureMainThread {
                self.reloadInputViews()
            }
        default: return
        }
    }

    private func observeHardwareKeyboardChanges() {
        guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad else { return }
        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [.GCKeyboardDidConnect, .GCKeyboardDidDisconnect]
        )
    }

    // MARK: - ThemeApplicable

    func updateBackgroundForNightMode(_ enabled: Bool) {
        #if compiler(>=6.4)
        let useAutomaticBackground = !enabled || usesVerticalBarInsets
        #else
        let useAutomaticBackground = !enabled
        #endif
        isOpaque = useAutomaticBackground
        underPageBackgroundColor = useAutomaticBackground ? nil : .black
    }

    /// Updates the `background-color` of the webview to match
    /// the theme if the webview is showing "about:blank" (nil).
    func applyTheme(theme: Theme) {
        self.theme = theme
        backgroundColor = theme.colors.layer1
        pullRefresh?.applyTheme(theme: theme)
        if url == nil {
            let backgroundColor = theme.colors.layer1.hexString
            evaluateJavascriptInDefaultContentWorld("document.documentElement.style.backgroundColor = '\(backgroundColor)';")
        }
    }

    // MARK: - Automation Support

    /// No effect in production. This function creates a sentinel UI element which
    /// can be detected by our automated tests if the TabWebView is leaked after a
    /// tab is closed.
    func addUITestMemoryLeakDetectionUIElement() {
        guard AppConstants.isRunningUITests, let keyWindow = UIWindow.keyWindow else { return }

        class TABWEBVIEW_LEAK_DETECTED: UIButton { }

        guard let root = keyWindow.rootViewController else { fatalError() }
        let uiTestScreen = keyWindow.bounds
        let viewFrame = CGRect(x: uiTestScreen.width / 2.0,
                               y: uiTestScreen.height / 2.0,
                               width: 5,
                               height: 5)
        let leakIdentifierView = TABWEBVIEW_LEAK_DETECTED(frame: viewFrame)
        leakIdentifierView.backgroundColor = UIColor.white
        leakIdentifierView.accessibilityIdentifier = AccessibilityIdentifiers.Browser.WebView.automationTestLeakIndicator
        leakIdentifierView.isAccessibilityElement = true
        leakIdentifierView.isUserInteractionEnabled = true
        leakIdentifierView.accessibilityTraits = [.button]
        root.view.addSubview(leakIdentifierView)
        uiTestLeakView = leakIdentifierView
    }
}
