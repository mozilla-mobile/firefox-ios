// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import UIKit

final class WallpaperEditorViewController: UIViewController, UIScrollViewDelegate {
    private enum UX {
        static let buttonSize: CGFloat = 44
        static let buttonsSpacing: CGFloat = 32
        static let buttonsBottomInset: CGFloat = 16
    }

    override var prefersStatusBarHidden: Bool { true }

    private let viewModel: WallpaperEditorViewModel
    private let onCancel: () -> Void
    private let onConfirm: (Result<Void, Error>) -> Void
    private var laidOutSize: CGSize = .zero
    private var isLoading = false

    // MARK: - UI Elements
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
    private lazy var overlayView: UIView = .build {
        $0.backgroundColor = self.viewModel.overlayColor
        $0.isUserInteractionEnabled = false
    }
    private lazy var cancelButton: UIButton = makeButton(
        imageName: StandardImageIdentifiers.Large.cross,
        a11yLabel: .CloseButtonTitle
    ) { [weak self] in
        self?.cancel()
    }
    private lazy var confirmButton: UIButton = makeButton(
        imageName: StandardImageIdentifiers.Large.checkmark,
        a11yLabel: String.Wallpapers.EditorConfirmA11yLabel
    ) { [weak self] in
        self?.confirm()
    }

    // MARK: - Initializers
    init(viewModel: WallpaperEditorViewModel,
         onCancel: @escaping () -> Void,
         onConfirm: @escaping (Result<Void, Error>) -> Void) {
        self.viewModel = viewModel
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupViews()
        applyButtonsTheme()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = scrollView.bounds.size
        guard size != laidOutSize, size.width > 0, size.height > 0 else { return }
        laidOutSize = size
        applyScrollState(viewportSize: size)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        viewModel.save(currentCrop: currentCrop(), isLandscape: isLandscape(scrollView.bounds.size))
        super.viewWillTransition(to: size, with: coordinator)
    }

    // MARK: - UIScrollViewDelegate
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    // MARK: - Private
    private func setupViews() {
        view.addSubviews(scrollView, overlayView, cancelButton, confirmButton)
        scrollView.addSubview(imageView)
        let imageSize = viewModel.image.size
        scrollView.contentSize = imageSize
        imageView.frame = CGRect(origin: .zero, size: imageSize)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            overlayView.topAnchor.constraint(equalTo: view.topAnchor),
            overlayView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            overlayView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlayView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            cancelButton.widthAnchor.constraint(equalToConstant: UX.buttonSize),
            cancelButton.heightAnchor.constraint(equalToConstant: UX.buttonSize),
            cancelButton.trailingAnchor.constraint(equalTo: view.centerXAnchor, constant: -UX.buttonsSpacing / 2),
            cancelButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor,
                                                 constant: -UX.buttonsBottomInset),

            confirmButton.widthAnchor.constraint(equalToConstant: UX.buttonSize),
            confirmButton.heightAnchor.constraint(equalToConstant: UX.buttonSize),
            confirmButton.leadingAnchor.constraint(equalTo: view.centerXAnchor, constant: UX.buttonsSpacing / 2),
            confirmButton.bottomAnchor.constraint(equalTo: cancelButton.bottomAnchor)
        ])
    }

    private func makeButton(imageName: String,
                            a11yLabel: String,
                            action: @escaping () -> Void) -> UIButton {
        var configuration: UIButton.Configuration
        if #available(iOS 26.0, *) {
            configuration = .glass()
        } else {
            configuration = .filled()
            configuration.cornerStyle = .capsule
        }
        configuration.image = UIImage.templateImageNamed(imageName)
        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityLabel = a11yLabel
        button.showsLargeContentViewer = true
        button.largeContentTitle = a11yLabel
        return button
    }

    private func applyButtonsTheme() {
        let style = viewModel.buttonsUserInterfaceStyle
        let theme: Theme = style == .light ? LightTheme() : DarkTheme()
        for button in [cancelButton, confirmButton] {
            button.overrideUserInterfaceStyle = style
            button.configuration?.baseForegroundColor = theme.colors.iconPrimary
            if #unavailable(iOS 26.0) {
                button.configuration?.baseBackgroundColor = theme.colors.layer2
            }
        }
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

    private func confirm() {
        setLoading(true)
        viewModel.confirm(currentCrop: currentCrop(),
                          isLandscape: isLandscape(scrollView.bounds.size)) { [weak self] result in
            if case .failure = result { self?.setLoading(false) }
            self?.onConfirm(result)
        }
    }

    private func cancel() {
        guard isLoading else {
            onCancel()
            return
        }
        viewModel.cancelConfirm()
        setLoading(false)
    }

    private func setLoading(_ isLoading: Bool) {
        self.isLoading = isLoading
        confirmButton.configuration?.showsActivityIndicator = isLoading
        confirmButton.isUserInteractionEnabled = !isLoading
        scrollView.isUserInteractionEnabled = !isLoading
    }
}
