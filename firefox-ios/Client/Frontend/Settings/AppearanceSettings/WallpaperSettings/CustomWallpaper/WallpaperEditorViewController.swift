// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import UIKit

final class WallpaperEditorViewController: UIViewController,
                                           Themeable,
                                           UIScrollViewDelegate {
    private enum UX {
        static let buttonSize: CGFloat = 44
        static let buttonsSpacing: CGFloat = 32
        static let buttonsInset: CGFloat = 16
    }

    private let viewModel: WallpaperEditorViewModel
    private let onCancel: () -> Void
    private let onConfirm: (Result<Void, Error>) -> Void
    var notificationCenter: NotificationProtocol
    var themeManager: ThemeManager
    var themeListenerCancellable: Any?
    let windowUUID: WindowUUID
    var currentWindowUUID: UUID? { windowUUID }

    var shouldUsePrivateOverride: Bool { return true }
    var shouldBeInPrivateTheme: Bool { return false }
    override var prefersStatusBarHidden: Bool { true }

    private var laidOutSize: CGSize = .zero
    private var portraitConstraints = [NSLayoutConstraint]()
    private var landscapeConstraints = [NSLayoutConstraint]()

    private lazy var scrollView: UIScrollView = .build {
        $0.delegate = self
        $0.contentInsetAdjustmentBehavior = .never
        $0.showsVerticalScrollIndicator = false
        $0.showsHorizontalScrollIndicator = false
        $0.bouncesZoom = true
    }
    private lazy var imageView: UIImageView = .build {
        $0.image = self.viewModel.image
    }
    private lazy var cancelButton: UIButton = makeButton(
        imageName: StandardImageIdentifiers.Large.cross,
        a11yLabel: .CloseButtonTitle
    ) { [weak self] in
        self?.onCancel()
    }
    private lazy var confirmButton: UIButton = makeButton(
        imageName: StandardImageIdentifiers.Large.checkmark,
        a11yLabel: String.Wallpapers.EditorConfirmA11yLabel
    ) { [weak self] in
        self?.confirm()
    }
    private let activityIndicator: UIActivityIndicatorView = .build {
        $0.style = .large
        $0.color = .white
        $0.hidesWhenStopped = true
    }

    init(viewModel: WallpaperEditorViewModel,
         windowUUID: WindowUUID,
         notificationCenter: NotificationProtocol = NotificationCenter.default,
         themeManager: ThemeManager = AppContainer.shared.resolve(),
         onCancel: @escaping () -> Void,
         onConfirm: @escaping (Result<Void, Error>) -> Void) {
        self.viewModel = viewModel
        self.windowUUID = windowUUID
        self.notificationCenter = notificationCenter
        self.themeManager = themeManager
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupViews()
        listenForThemeChanges(withNotificationCenter: notificationCenter)
        applyTheme()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = scrollView.bounds.size
        guard size != laidOutSize, size.width > 0, size.height > 0 else { return }
        laidOutSize = size
        applyScrollState(viewportSize: size)
        updateButtonsLayout(isLandscape: isLandscape(size))
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        viewModel.save(currentCrop: currentCrop(), isLandscape: isLandscape(scrollView.bounds.size))
        super.viewWillTransition(to: size, with: coordinator)
    }

    func applyTheme() {
        let colors = themeManager.getCurrentTheme(for: windowUUID).colors
        for button in [cancelButton, confirmButton] {
            button.tintColor = colors.iconPrimary
            button.backgroundColor = colors.layer2
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    private func setupViews() {
        view.addSubviews(scrollView, cancelButton, confirmButton, activityIndicator)
        scrollView.addSubview(imageView)
        let imageSize = viewModel.image.size
        scrollView.contentSize = imageSize
        imageView.frame = CGRect(origin: .zero, size: imageSize)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            cancelButton.widthAnchor.constraint(equalToConstant: UX.buttonSize),
            cancelButton.heightAnchor.constraint(equalToConstant: UX.buttonSize),
            confirmButton.widthAnchor.constraint(equalToConstant: UX.buttonSize),
            confirmButton.heightAnchor.constraint(equalToConstant: UX.buttonSize),
            cancelButton.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -UX.buttonsInset),
            confirmButton.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -UX.buttonsInset),

            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        portraitConstraints = [
            cancelButton.trailingAnchor.constraint(equalTo: view.centerXAnchor, constant: -UX.buttonsSpacing / 2),
            confirmButton.leadingAnchor.constraint(equalTo: view.centerXAnchor, constant: UX.buttonsSpacing / 2)
        ]
        landscapeConstraints = [
            cancelButton.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: UX.buttonsInset),
            confirmButton.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -UX.buttonsInset)
        ]
        NSLayoutConstraint.activate(portraitConstraints)
    }

    private func makeButton(imageName: String,
                            a11yLabel: String,
                            action: @escaping () -> Void) -> UIButton {
        let button: UIButton = .build {
            $0.setImage(UIImage(named: imageName)?.withRenderingMode(.alwaysTemplate), for: .normal)
            $0.layer.cornerRadius = UX.buttonSize / 2
            $0.accessibilityLabel = a11yLabel
            $0.showsLargeContentViewer = true
            $0.largeContentTitle = a11yLabel
            $0.addAction(UIAction { _ in action() }, for: .touchUpInside)
        }
        return button
    }

    private func isLandscape(_ size: CGSize) -> Bool {
        size.width > size.height
    }

    private func currentCrop() -> CGRect {
        viewModel.crop(zoomScale: scrollView.zoomScale,
                       contentOffset: scrollView.contentOffset,
                       viewportSize: scrollView.bounds.size)
    }

    private func applyScrollState(viewportSize: CGSize) {
        let minimumZoomScale = viewModel.minimumZoomScale(viewportSize: viewportSize)
        scrollView.minimumZoomScale = minimumZoomScale
        scrollView.maximumZoomScale = minimumZoomScale * viewModel.maximumZoomMultiplier
        let state = viewModel.scrollState(isLandscape: isLandscape(viewportSize), viewportSize: viewportSize)
        scrollView.zoomScale = state.zoomScale
        scrollView.contentOffset = state.contentOffset
    }

    private func updateButtonsLayout(isLandscape: Bool) {
        NSLayoutConstraint.deactivate(isLandscape ? portraitConstraints : landscapeConstraints)
        NSLayoutConstraint.activate(isLandscape ? landscapeConstraints : portraitConstraints)
    }

    private func confirm() {
        setLoading(true)
        viewModel.confirm(currentCrop: currentCrop(),
                          isLandscape: isLandscape(scrollView.bounds.size)) { [weak self] result in
            if case .failure = result { self?.setLoading(false) }
            self?.onConfirm(result)
        }
    }

    private func setLoading(_ isLoading: Bool) {
        if isLoading {
            activityIndicator.startAnimating()
        } else {
            activityIndicator.stopAnimating()
        }
        cancelButton.isEnabled = !isLoading
        confirmButton.isEnabled = !isLoading
        scrollView.isUserInteractionEnabled = !isLoading
    }
}
