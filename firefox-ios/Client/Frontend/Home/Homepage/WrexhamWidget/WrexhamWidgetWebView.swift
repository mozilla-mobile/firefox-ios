// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import WebKit

/// Renders the Wrexham widget's web content. The widget is loaded as the page itself, not in an iframe, so load
/// failures come straight from WebKit. The widget's messenger sees the `framedWidget` handler and sends the framed
/// widgets protocol envelopes to it instead of to `window.parent`.
@MainActor
final class WrexhamWidgetWebView: UIView, WKNavigationDelegate, WKUIDelegate {
    private enum UX {
        static let readyTimeout: TimeInterval = 10
        static let messageHandlerName = "framedWidget"
    }

    var onMessage: ((WrexhamWidgetMessage) -> Void)?
    var onOpenURL: ((URL) -> Void)?
    var onLoadFailed: (() -> Void)?

    private var configuration: WrexhamWidgetConfiguration?
    private var selectedView: WrexhamWidgetView = .matches
    private var readyTimer: Timer?
    private var isReady = false

    private lazy var webView: WKWebView = {
        let webConfiguration = WKWebViewConfiguration()
        webConfiguration.websiteDataStore = .nonPersistent()
        webConfiguration.userContentController.add(
            WeakScriptMessageHandler(delegate: self),
            name: UX.messageHandlerName
        )
        let webView = WKWebView(frame: .zero, configuration: webConfiguration)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.bouncesZoom = false
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.showsHorizontalScrollIndicator = false
        webView.allowsLinkPreview = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.navigationDelegate = self
        webView.uiDelegate = self
        return webView
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Loads the widget, unless it is already showing the same configuration.
    func load(configuration: WrexhamWidgetConfiguration, view: WrexhamWidgetView) {
        guard configuration != self.configuration else {
            show(view: view)
            return
        }
        self.configuration = configuration
        self.selectedView = view
        reload()
    }

    /// - Parameter canReusePage: whether the loaded page can run the reload itself, which is false after its web
    ///   content process terminated.
    func reload(canReusePage: Bool = true) {
        guard let configuration else {
            onLoadFailed?()
            return
        }
        isReady = false
        startReadyTimer()
        let url = configuration.url(for: selectedView)
        guard canReusePage,
              let currentURL = webView.url,
              Self.removingFragment(currentURL) == Self.removingFragment(url)
        else {
            webView.load(URLRequest(url: url))
            return
        }
        // Loading a URL that only differs by its fragment doesn't reload the page, it only fires `hashchange`.
        webView.callAsyncJavaScript(
            "location.hash = fragment; location.reload()",
            arguments: ["fragment": configuration.fragment(for: selectedView)],
            in: nil,
            in: .page
        )
    }

    private static func removingFragment(_ url: URL) -> URL {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.fragment = nil
        return components?.url ?? url
    }

    /// Switches the widget's view by changing only the fragment, so the widget gets a `hashchange`.
    func show(view: WrexhamWidgetView) {
        guard view != selectedView, let configuration else { return }
        selectedView = view
        webView.callAsyncJavaScript(
            "location.hash = fragment",
            arguments: ["fragment": configuration.fragment(for: view)],
            in: nil,
            in: .page
        )
    }

    func applyInterfaceStyle(_ style: UIUserInterfaceStyle) {
        webView.overrideUserInterfaceStyle = style
    }

    /// Backstop for a page that loads but never reports `widget_ready`.
    private func startReadyTimer() {
        readyTimer?.invalidate()
        readyTimer = Timer.scheduledTimer(withTimeInterval: UX.readyTimeout, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isReady else { return }
                self.onLoadFailed?()
            }
        }
    }

    private func fail() {
        readyTimer?.invalidate()
        onLoadFailed?()
    }

    fileprivate func didReceive(scriptMessage: WKScriptMessage) {
        let origin = scriptMessage.frameInfo.securityOrigin
        guard scriptMessage.frameInfo.isMainFrame,
              configuration?.isOrigin(scheme: origin.protocol, host: origin.host, port: origin.port) == true,
              let message = WrexhamWidgetMessage(body: scriptMessage.body, channel: WrexhamWidgetConfiguration.channel)
        else { return }

        switch message {
        case .ready:
            isReady = true
            readyTimer?.invalidate()
        case .error(_, let isTerminal) where isTerminal:
            fail()
        default:
            break
        }
        onMessage?(message)
    }

    // MARK: - WKNavigationDelegate

    /// Only the widget's own origin may load in the web view. Links the user taps open in the browser instead.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        if navigationAction.navigationType == .linkActivated {
            decisionHandler(.cancel)
            if let url { openIfAllowed(url) }
            return
        }
        let isWidget = navigationAction.targetFrame?.isMainFrame == true && isWidgetOrigin(url)
        decisionHandler(isWidget ? .allow : .cancel)
    }

    /// HTTP errors still load a page, so they are caught here instead of in `didFailProvisionalNavigation`.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        let statusCode = (navigationResponse.response as? HTTPURLResponse)?.statusCode ?? 200
        guard navigationResponse.isForMainFrame, statusCode >= 400 else {
            decisionHandler(.allow)
            return
        }
        decisionHandler(.cancel)
        fail()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: Error) {
        fail()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: Error) {
        guard !isReady else { return }
        fail()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        reload(canReusePage: false)
    }

    // MARK: - WKUIDelegate

    /// `target="_blank"` links from the widget.
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            openIfAllowed(url)
        }
        return nil
    }

    private func openIfAllowed(_ url: URL) {
        guard url.scheme == "https" else { return }
        onOpenURL?(url)
    }

    private func isWidgetOrigin(_ url: URL?) -> Bool {
        guard let url, let scheme = url.scheme, let host = url.host else { return false }
        return configuration?.isOrigin(scheme: scheme, host: host, port: url.port ?? 0) == true
    }
}

/// Breaks the retain cycle between `WKUserContentController` and the view that handles its messages.
@MainActor
private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var delegate: WrexhamWidgetWebView?

    init(delegate: WrexhamWidgetWebView) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.didReceive(scriptMessage: message)
    }
}
