// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ComponentLibrary
import SwiftUI

/// Presents the autofill bottom sheets (passwords, payment methods, addresses and the password generator) the same
/// way as other sheets in the app, e.g. the Ad Blocker settings: a navigation controller with a centered title, a
/// grabber and a leading close button.
@MainActor
enum AutofillBottomSheet {
    /// Presents an `AutofillBottomSheetView` showing `model`.
    /// `onDismiss` is called when the user swipes the sheet away or taps the close button.
    static func present<Model: AutofillBottomSheetModel>(model: Model,
                                                         title: String,
                                                         closeButtonA11yIdentifier: String,
                                                         isResizable: Bool = true,
                                                         windowUUID: WindowUUID,
                                                         router: Router,
                                                         animated: Bool = true,
                                                         onDismiss: @escaping () -> Void = {}) {
        let hostingController = AutofillBottomSheetHostingController(
            rootView: AutofillBottomSheetView(windowUUID: windowUUID, model: model)
        )
        hostingController.onDismiss = onDismiss
        present(child: hostingController,
                title: title,
                closeButtonA11yIdentifier: closeButtonA11yIdentifier,
                isResizable: isResizable,
                windowUUID: windowUUID,
                router: router,
                animated: animated)
    }

    /// `willDismiss()` is called on `child` when the user swipes the sheet away or taps the close button.
    /// When `isResizable` is `false` the sheet keeps the height of its content and shows no grabber.
    static func present(child: BottomSheetChild,
                        title: String,
                        closeButtonA11yIdentifier: String,
                        isResizable: Bool = true,
                        windowUUID: WindowUUID,
                        router: Router,
                        animated: Bool = true) {
        let sheetViewController = AutofillBottomSheetViewController(
            windowUUID: windowUUID,
            title: title,
            closeButtonA11yIdentifier: closeButtonA11yIdentifier,
            isResizable: isResizable,
            child: child
        )
        sheetViewController.onClose = { [weak router] in
            router?.dismiss(animated: true, completion: nil)
        }
        let navigationController = DismissableNavigationViewController(rootViewController: sheetViewController)
        if let sheet = navigationController.sheetPresentationController {
            sheetViewController.configure(sheet: sheet)
        }
        router.present(navigationController, animated: animated) { [weak child] in
            child?.willDismiss()
        }
    }
}

/// Shows `child` below a navigation bar. The sheet opens as tall as the content, but no taller than
/// `UX.maxDefaultHeightRatio` of the screen. Only when the content doesn't fit, the user can drag it up to the
/// full height.
final class AutofillBottomSheetViewController: UIViewController, Themeable {
    private enum UX {
        static let maxDefaultHeightRatio: CGFloat = 0.6
        static let contentDetentIdentifier = "autofillContent"
        static let logoSize: CGFloat = 24
        static let logoTitleSpacing: CGFloat = 6
        static let maxContentWidth: CGFloat = 600
    }

    let child: BottomSheetChild
    let isResizable: Bool
    /// Dismisses the sheet after the close button is tapped. Falls back to `dismiss(animated:)` when `nil`.
    var onClose: (() -> Void)?
    let windowUUID: WindowUUID
    var currentWindowUUID: UUID? { windowUUID }
    var themeManager: ThemeManager
    var themeListenerCancellable: Any?
    private let notificationCenter: NotificationProtocol
    /// Height of the navigation bar plus the content, used by the default sheet detent.
    private(set) var contentHeight: CGFloat = 0
    /// The tallest height the sheet can have, as last reported by the sheet presentation controller.
    private(set) var maximumDetentValue: CGFloat = 0

    var offersLargeDetent: Bool {
        Self.offersLargeDetent(isResizable: isResizable,
                               contentHeight: contentHeight,
                               maximumDetentValue: maximumDetentValue)
    }

    /// Whether the content is taller than the default detent, so the user needs the large detent to see all of it.
    static func offersLargeDetent(isResizable: Bool, contentHeight: CGFloat, maximumDetentValue: CGFloat) -> Bool {
        isResizable && maximumDetentValue > 0 && contentHeight > maximumDetentValue * UX.maxDefaultHeightRatio
    }

    private lazy var titleLabel: UILabel = .build {
        $0.font = FXFontStyles.Bold.body.scaledFont()
        $0.adjustsFontForContentSizeCategory = true
        $0.accessibilityTraits.insert(.header)
    }

    private lazy var titleView: UIStackView = {
        let logo: UIImageView = .build {
            $0.image = UIImage(named: ImageIdentifiers.homeHeaderLogoBall)
            $0.contentMode = .scaleAspectFit
        }
        NSLayoutConstraint.activate([
            logo.widthAnchor.constraint(equalToConstant: UX.logoSize),
            logo.heightAnchor.constraint(equalToConstant: UX.logoSize)
        ])
        let stackView = UIStackView(arrangedSubviews: [logo, titleLabel])
        stackView.alignment = .center
        stackView.spacing = UX.logoTitleSpacing
        return stackView
    }()

    private lazy var scrollView: UIScrollView = .build {
        $0.showsHorizontalScrollIndicator = false
    }

    init(windowUUID: WindowUUID,
         title: String,
         closeButtonA11yIdentifier: String,
         isResizable: Bool = true,
         child: BottomSheetChild,
         themeManager: ThemeManager = AppContainer.shared.resolve(),
         notificationCenter: NotificationProtocol = NotificationCenter.default) {
        self.windowUUID = windowUUID
        self.child = child
        self.isResizable = isResizable
        self.themeManager = themeManager
        self.notificationCenter = notificationCenter
        super.init(nibName: nil, bundle: nil)
        self.title = title
        titleLabel.text = title
        navigationItem.titleView = titleView
        navigationItem.largeTitleDisplayMode = .never
        let closeButton = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in
            self?.close()
        })
        closeButton.accessibilityLabel = .CloseButtonTitle
        closeButton.accessibilityIdentifier = closeButtonA11yIdentifier
        navigationItem.leftBarButtonItem = closeButton
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(sheet: UISheetPresentationController) {
        attachToBottom(sheet: sheet)
        guard #available(iOS 16.0, *) else {
            sheet.prefersGrabberVisible = isResizable
            sheet.detents = isResizable ? [.medium(), .large()] : [.medium()]
            return
        }
        sheet.detents = makeDetents()
        sheet.prefersGrabberVisible = offersLargeDetent
        sheet.selectedDetentIdentifier = UISheetPresentationController.Detent.Identifier(UX.contentDetentIdentifier)
    }

    /// iPadOS floats sheets in the middle of the screen. One that doesn't use page sizing and asks to be wider than
    /// the screen is attached to the bottom instead.
    private func attachToBottom(sheet: UISheetPresentationController) {
        guard #available(iOS 17.0, *) else { return }
        sheet.prefersPageSizing = false
        sheet.presentedViewController.preferredContentSize = UIView.layoutFittingExpandedSize
    }

    @available(iOS 16.0, *)
    private func makeDetents() -> [UISheetPresentationController.Detent] {
        let identifier = UISheetPresentationController.Detent.Identifier(UX.contentDetentIdentifier)
        let contentDetent = UISheetPresentationController.Detent.custom(identifier: identifier) { [weak self] context in
            guard let self else { return nil }
            updateMaximumDetentValue(context.maximumDetentValue)
            let maxHeightRatio = isResizable ? UX.maxDefaultHeightRatio : 1
            return min(contentHeight, context.maximumDetentValue * maxHeightRatio)
        }
        return offersLargeDetent ? [contentDetent, .large()] : [contentDetent]
    }

    private func updateMaximumDetentValue(_ value: CGFloat) {
        guard abs(value - maximumDetentValue) > 0.5 else { return }
        maximumDetentValue = value
        // The detents can't be replaced while the sheet resolves them.
        DispatchQueue.main.async { [weak self] in
            self?.updateDetents()
        }
    }

    private func updateDetents() {
        guard #available(iOS 16.0, *), let sheet = navigationController?.sheetPresentationController else { return }
        let hasLargeDetent = sheet.detents.contains { $0.identifier == .large }
        sheet.animateChanges {
            if hasLargeDetent != offersLargeDetent {
                sheet.detents = makeDetents()
                sheet.prefersGrabberVisible = offersLargeDetent
            }
            sheet.invalidateDetents()
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(scrollView)
        addChild(child)
        scrollView.addSubview(child.view)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        scrollView.pinToSuperview()
        let fullWidth = child.view.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        fullWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            child.view.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            child.view.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            child.view.centerXAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerXAnchor),
            child.view.widthAnchor.constraint(lessThanOrEqualToConstant: UX.maxContentWidth),
            fullWidth,
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
        child.didMove(toParent: self)
        setContentScrollView(scrollView, for: .top)

        listenForThemeChanges(withNotificationCenter: notificationCenter)
        applyTheme()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateContentHeight()
    }

    override func preferredContentSizeDidChange(forChildContentContainer container: UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
        updateContentHeight()
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }

    func close() {
        child.willDismiss()
        guard let onClose else {
            dismiss(animated: true)
            return
        }
        onClose()
    }

    private func updateContentHeight() {
        guard #available(iOS 16.0, *), view.bounds.width > 0 else { return }
        let childHeight = child.view.systemLayoutSizeFitting(
            CGSize(width: min(view.bounds.width, UX.maxContentWidth), height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        let height = childHeight + (navigationController?.navigationBar.frame.maxY ?? 0)
        guard abs(height - contentHeight) > 0.5 else { return }
        contentHeight = height
        updateDetents()
    }

    // MARK: - Themeable
    func applyTheme() {
        let colors = themeManager.getCurrentTheme(for: windowUUID).colors
        view.backgroundColor = colors.layer1
        titleLabel.textColor = colors.textPrimary
    }
}

/// Hosts an `AutofillBottomSheetView` and reports its size to the sheet as the content changes.
final class AutofillBottomSheetHostingController<Model: AutofillBottomSheetModel>:
    UIHostingController<AutofillBottomSheetView<Model>>, BottomSheetChild {
    var onDismiss: () -> Void = {}

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        if #available(iOS 16.0, *) {
            sizingOptions = [.preferredContentSize]
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        view.invalidateIntrinsicContentSize()
    }

    func willDismiss() {
        onDismiss()
    }
}
