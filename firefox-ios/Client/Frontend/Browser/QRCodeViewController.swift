// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
// AVCaptureSession is threadsafe even though it is not Sendable
@preconcurrency import AVFoundation
import Shared
import Common
import WebEngine

protocol QRCodeViewControllerDelegate: AnyObject {
    @MainActor
    func didScanQRCodeWithURL(_ url: URL)
    @MainActor
    func didScanQRCodeWithTextContent(_ content: TextContentDetector.DetectedType?, rawText: String)
    @MainActor
    var qrCodeScanningPermissionLevel: QRCodeScanPermissions { get }
}

/// Defines client behavior when scanning QR code content with security implications (i.e. URLs)
enum QRCodeScanPermissions {
    /// Standard; scanned URLs will prompt users before opening.
    case `default`
    /// Scanned URLs will not prompt users before opening (sign-in flow etc.)
    case allowURLsWithoutPrompt
}

private enum QRCodeViewControllerState {
    case scanning
    case promptingUser
}

class QRCodeViewController: UIViewController {
    private enum UX {
        static let navigationBarBackgroundColor = UIColor.black
        static let navigationBarTitleColor = UIColor.white
        static let maskViewBackgroundColor = UIColor.black.withAlphaComponent(0.5)
        static let isLightingNavigationItemColor = UIColor(red: 0.45, green: 0.67, blue: 0.84, alpha: 1)
        static let viewBackgroundDeniedColor = UIColor.black
        static let scanLineHeight: CGFloat = 6
        static let contentPadding: CGFloat = 16
        static let scanBorderSizeRatio: CGFloat = 2 / 3
    }

    weak var qrCodeDelegate: QRCodeViewControllerDelegate?
    weak var dismissHandler: QRCodeDismissHandler?

    private var state: QRCodeViewControllerState = .scanning

    nonisolated private let captureSession: AVCaptureSession = {
        let session = AVCaptureSession()
        session.sessionPreset = AVCaptureSession.Preset.high
        return session
    }()

    private lazy var captureDevice: AVCaptureDevice? = {
        return AVCaptureDevice.default(for: AVMediaType.video)
    }()

    private var videoPreviewLayer: AVCaptureVideoPreviewLayer?

    private let scanLine: UIImageView = .build { imageView in
        imageView.image = UIImage(named: ImageIdentifiers.qrCodeScanLine)
    }

    private let scanBorder: UIImageView = .build { imageView in
        imageView.image = UIImage(named: ImageIdentifiers.qrCodeScanBorder)
    }

    private lazy var instructionsLabel: UILabel = .build { label in
        label.text = .ScanQRCodeInstructionsLabel
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.setContentCompressionResistancePriority(.defaultHigh + 1, for: .vertical)
    }

    private var maskView: UIView = .build { view in
        view.backgroundColor = UX.maskViewBackgroundColor
    }
    private var isAnimationing = false
    private var isLightOn = false
    private var shapeLayer = CAShapeLayer()

    private var scanLineTopConstraint: NSLayoutConstraint?

    private let logger: Logger
    private let urlFormatter: URLFormatter

    init(logger: Logger = DefaultLogger.shared,
         urlFormatter: URLFormatter = DefaultURLFormatter()) {
        self.logger = logger
        self.urlFormatter = urlFormatter
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        guard let captureDevice = captureDevice else {
            dismissController()
            return
        }

        navigationItem.title = .ScanQRCodeViewTitle

        // Setup the NavigationBar
        navigationController?.navigationBar.barTintColor = UX.navigationBarBackgroundColor
        navigationController?.navigationBar.titleTextAttributes = [
            NSAttributedString.Key.foregroundColor: UX.navigationBarTitleColor
        ]

        // Setup the NavigationItem
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            image: UIImage(
                named: StandardImageIdentifiers.Large.chevronLeft
            )?.imageFlippedForRightToLeftLayoutDirection(),
            style: .plain,
            target: self,
            action: #selector(goBack)
        )
        navigationItem.leftBarButtonItem?.tintColor = UIColor.white

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(named: StandardImageIdentifiers.Large.lightning),
            style: .plain,
            target: self,
            action: #selector(openLight))
        navigationItem.rightBarButtonItem?.tintColor = .white
        if !captureDevice.hasTorch { navigationItem.rightBarButtonItem?.isEnabled = false }

        let getAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: AVMediaType.video)
        if getAuthorizationStatus != .denied {
            setupCamera()
        } else {
            view.backgroundColor = UX.viewBackgroundDeniedColor
            navigationItem.rightBarButtonItem?.isEnabled = false
            presentAlert()
        }

        setupVideoPreviewLayer()

        setupConstraints()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        isAnimationing = true
        startScanLineAnimation()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        self.captureSession.stopRunning()
        stopScanLineAnimation()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        videoPreviewLayer?.frame = view.bounds
        applyShapeLayer()
    }

    private func presentAlert() {
        let alert = UIAlertController.cameraAccessDisabledAlert { _ in
            self.dismissController()
        }
        present(alert, animated: true)
    }

    private func presentConfirmationAlert(urlDisplayString: String,
                                          onCancel: @escaping (UIAlertAction) -> Void,
                                          onConfirm: @escaping (UIAlertAction) -> Void) {
        let confirmationAlert = UIAlertController(
            title: String(format: .ScanQRCodeConfirmOpenURLMessage, AppName.shortName.rawValue),
            message: urlDisplayString,
            preferredStyle: .alert)

        let cancelAction = UIAlertAction(title: .ScanQRCodeURLPromptDenyButton,
                                         style: .cancel,
                                         handler: onCancel)
        let openURLAction = UIAlertAction(title: .ScanQRCodeURLPromptAllowButton,
                                          style: .default,
                                          handler: onConfirm)

        confirmationAlert.addAction(cancelAction)
        confirmationAlert.addAction(openURLAction)

        self.present(confirmationAlert, animated: true)
    }

    private func applyShapeLayer() {
        shapeLayer.removeFromSuperlayer()
        let rectPath = UIBezierPath(rect: view.bounds)
        rectPath.append(UIBezierPath(rect: scanBorder.frame).reversing())
        shapeLayer.path = rectPath.cgPath
        maskView.layer.mask = shapeLayer
    }

    private func setupConstraints() {
        view.addSubview(maskView)
        view.addSubview(scanBorder)
        view.addSubview(scanLine)
        view.addSubview(instructionsLabel)

        scanLineTopConstraint = scanLine.topAnchor.constraint(equalTo: scanBorder.topAnchor,
                                                              constant: UX.scanLineHeight)
        scanLineTopConstraint?.isActive = true

        let safeArea = view.safeAreaLayoutGuide
        // Scan border takes 2/3 of the shorter safe area side, shrinking further when the label needs the space.
        let preferredWidth = scanBorder.widthAnchor.constraint(equalTo: safeArea.widthAnchor,
                                                               multiplier: UX.scanBorderSizeRatio)
        preferredWidth.priority = .defaultHigh
        let preferredCenterY = scanBorder.centerYAnchor.constraint(equalTo: safeArea.centerYAnchor)
        preferredCenterY.priority = .defaultLow

        NSLayoutConstraint.activate([
            maskView.topAnchor.constraint(equalTo: view.topAnchor),
            maskView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            maskView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            maskView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            scanBorder.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            preferredCenterY,
            preferredWidth,
            scanBorder.widthAnchor.constraint(lessThanOrEqualTo: safeArea.heightAnchor,
                                              multiplier: UX.scanBorderSizeRatio),
            scanBorder.topAnchor.constraint(greaterThanOrEqualTo: safeArea.topAnchor, constant: UX.contentPadding),
            scanBorder.heightAnchor.constraint(equalTo: scanBorder.widthAnchor),

            scanLine.leadingAnchor.constraint(equalTo: scanBorder.leadingAnchor),
            scanLine.widthAnchor.constraint(equalTo: scanBorder.widthAnchor),
            scanLine.heightAnchor.constraint(equalToConstant: UX.scanLineHeight),

            instructionsLabel.topAnchor.constraint(equalTo: scanBorder.bottomAnchor, constant: 30),
            instructionsLabel.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: UX.contentPadding),
            instructionsLabel.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -UX.contentPadding),
            instructionsLabel.bottomAnchor.constraint(lessThanOrEqualTo: safeArea.bottomAnchor,
                                                      constant: -UX.contentPadding),
        ])
    }

    private func setupVideoPreviewLayer() {
        guard let videoPreviewLayer = self.videoPreviewLayer else { return }
        switch UIDevice.current.orientation {
        case .portrait:
            videoPreviewLayer.connection?.videoOrientation = AVCaptureVideoOrientation.portrait
        case .landscapeLeft:
            videoPreviewLayer.connection?.videoOrientation = AVCaptureVideoOrientation.landscapeRight
        case .landscapeRight:
            videoPreviewLayer.connection?.videoOrientation = AVCaptureVideoOrientation.landscapeLeft
        case .portraitUpsideDown:
            videoPreviewLayer.connection?.videoOrientation = AVCaptureVideoOrientation.portraitUpsideDown
        default:
            videoPreviewLayer.connection?.videoOrientation = AVCaptureVideoOrientation.portrait
        }
    }

    @objc
    func startScanLineAnimation() {
        if !isAnimationing {
            return
        }
        view.layoutIfNeeded()
        view.setNeedsLayout()
        UIView.animate(withDuration: 2.4,
                       delay: 0,
                       options: [.repeat],
                       animations: {
            self.scanLineTopConstraint?.constant = self.scanBorder.frame.size.height - UX.scanLineHeight
            self.view.layoutIfNeeded()
        }) { (value: Bool) in
            self.scanLineTopConstraint?.constant = UX.scanLineHeight
            self.perform(#selector(self.startScanLineAnimation), with: nil, afterDelay: 0)
        }
    }

    func stopScanLineAnimation() {
        isAnimationing = false
    }

    @objc
    func goBack() {
        dismissController()
    }

    @objc
    func openLight() {
        guard let captureDevice = self.captureDevice else { return }

        if isLightOn {
            do {
                try captureDevice.lockForConfiguration()
                captureDevice.torchMode = AVCaptureDevice.TorchMode.off
                captureDevice.unlockForConfiguration()
                navigationItem.rightBarButtonItem?.image = UIImage(named: StandardImageIdentifiers.Large.lightning)
                navigationItem.rightBarButtonItem?.tintColor = .white
            } catch {}
        } else {
            do {
                try captureDevice.lockForConfiguration()
                captureDevice.torchMode = AVCaptureDevice.TorchMode.on
                captureDevice.unlockForConfiguration()
                navigationItem.rightBarButtonItem?.image = UIImage(named: StandardImageIdentifiers.Large.lightningFill)
                navigationItem.rightBarButtonItem?.tintColor = UX.isLightingNavigationItemColor
            } catch {}
        }
        isLightOn = !isLightOn
    }

    func setupCamera() {
        guard let captureDevice = captureDevice else {
            dismissController()
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: captureDevice)
            captureSession.addInput(input)
        } catch {}
        let output = AVCaptureMetadataOutput()
        if captureSession.canAddOutput(output) {
            captureSession.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
            output.metadataObjectTypes = [AVMetadataObject.ObjectType.qr]
        }
        let videoPreviewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
        videoPreviewLayer.videoGravity = AVLayerVideoGravity.resizeAspectFill
        videoPreviewLayer.frame = view.bounds
        view.layer.addSublayer(videoPreviewLayer)
        self.videoPreviewLayer = videoPreviewLayer
        DispatchQueue.global().async {
            self.captureSession.startRunning()
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in
            self.setupVideoPreviewLayer()
        }, completion: nil)
    }

    private func dismissController(_ completion: (() -> Void)? = nil) {
        dismissHandler?.dismiss(completion)
    }

    // MARK: - Utilities

    private func promptPreviewURL(for url: URL) -> String? {
        let websiteHost: String?
        if #available(iOS 16.0, *) {
            websiteHost = url.host()
        } else {
            websiteHost = url.host
        }
        return websiteHost
    }
}

extension QRCodeViewController: @MainActor AVCaptureMetadataOutputObjectsDelegate {
    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard state == .scanning else { return }

        func cleanUpAndRemoveQRCodeScanner() {
            stopScanLineAnimation()
            dismissController()
        }

        func openScannedQRCodeURL(_ url: URL) {
            qrCodeDelegate?.didScanQRCodeWithURL(url)
            cleanUpAndRemoveQRCodeScanner()
        }

        func openScannedQRCodeTextContent(_ content: TextContentDetector.DetectedType?, rawText: String) {
            qrCodeDelegate?.didScanQRCodeWithTextContent(content, rawText: rawText)
            cleanUpAndRemoveQRCodeScanner()
        }

        if metadataObjects.isEmpty {
            captureSession.stopRunning()
            let alert = AlertController(title: "", message: .ScanQRCodeInvalidDataErrorMessage, preferredStyle: .alert)
            alert.addAction(
                UIAlertAction(title: .ScanQRCodeErrorOKButton,
                              style: .default,
                              handler: { (UIAlertAction) in
                self.captureSession.startRunning()
            }),
                accessibilityIdentifier: AccessibilityIdentifiers.Settings.FirefoxAccount.qrScanFailedAlertOkButton)
            present(alert, animated: true, completion: nil)
        } else {
            if let metaData = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
               let qrCodeDelegate = self.qrCodeDelegate,
               let text = metaData.stringValue {
                captureSession.stopRunning()
                let shouldPrompt = qrCodeDelegate.qrCodeScanningPermissionLevel != .allowURLsWithoutPrompt
                // Open QR codes only when they are recognized as webpages, otherwise open as text
                if let url = urlFormatter.getURL(entry: text), url.isWebPage(), url.baseDomain != nil {
                    if shouldPrompt {
                        // Prompt users before opening scanned URL. Show shortened host (if possible) as the preview.
                        state = .promptingUser
                        let websiteHost = promptPreviewURL(for: url)
                        presentConfirmationAlert(urlDisplayString: websiteHost ?? text,
                                                 onCancel: { _ in cleanUpAndRemoveQRCodeScanner() },
                                                 onConfirm: { _ in openScannedQRCodeURL(url) })
                        return
                    } else {
                        openScannedQRCodeURL(url)
                    }
                } else {
                    let content = TextContentDetector.detectTextContent(text)

                    // If we should prompt for URLs and our text type has detected a website link, show alert first
                    switch (shouldPrompt, content) {
                    case (true, .link(let url)):
                        // Prompt users before opening scanned URL. Show shortened host (if possible) as the preview.
                        state = .promptingUser
                        let websiteHost = promptPreviewURL(for: url)
                        presentConfirmationAlert(urlDisplayString: websiteHost ?? text,
                                                 onCancel: { _ in cleanUpAndRemoveQRCodeScanner() },
                                                 onConfirm: { _ in openScannedQRCodeTextContent(content, rawText: text) })
                        return
                    default:
                        openScannedQRCodeTextContent(content, rawText: text)
                    }
                }
            }
            cleanUpAndRemoveQRCodeScanner()
        }
    }
}

class QRCodeNavigationController: UINavigationController {
    override open var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }
}
