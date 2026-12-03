// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import PhotosUI
import UIKit

final class CustomWallpaperCoordinator: BaseCoordinator, ParentCoordinatorDelegate {
    private weak var parentCoordinatorDelegate: ParentCoordinatorDelegate?
    private let windowUUID: WindowUUID
    private let wallpaperManager: WallpaperManagerInterface
    private let imageLoader: PickedImageLoading
    private let telemetry: CustomWallpaperTelemetryProtocol
    private let logger: Logger
    private let onLoadingFinished: @MainActor () -> Void
    private let onWallpaperSet: @MainActor () -> Void

    init(router: Router,
         windowUUID: WindowUUID,
         wallpaperManager: WallpaperManagerInterface = WallpaperManager(),
         imageLoader: PickedImageLoading = PickedImageLoader(),
         telemetry: CustomWallpaperTelemetryProtocol = CustomWallpaperTelemetry(),
         logger: Logger = DefaultLogger.shared,
         parentCoordinatorDelegate: ParentCoordinatorDelegate?,
         onLoadingFinished: @escaping @MainActor () -> Void,
         onWallpaperSet: @escaping @MainActor () -> Void) {
        self.windowUUID = windowUUID
        self.wallpaperManager = wallpaperManager
        self.imageLoader = imageLoader
        self.telemetry = telemetry
        self.logger = logger
        self.parentCoordinatorDelegate = parentCoordinatorDelegate
        self.onLoadingFinished = onLoadingFinished
        self.onWallpaperSet = onWallpaperSet
        super.init(router: router)
    }

    func start() {
        guard !childCoordinators.contains(where: { $0 is PhotoPickerCoordinator }) else { return }
        let coordinator = PhotoPickerCoordinator(parentCoordinatorDelegate: self,
                                                 router: router,
                                                 photoPickerReason: .wallpaper) { [weak self] results in
            self?.didPick(results)
        }
        add(child: coordinator)
        coordinator.start()
    }

    // MARK: - ParentCoordinatorDelegate
    func didFinish(from childCoordinator: Coordinator) {
        remove(child: childCoordinator)
    }

    private func didPick(_ results: [PHPickerResult]) {
        guard !results.isEmpty else {
            onLoadingFinished()
            finish()
            return
        }
        imageLoader.loadImage(from: results) { [weak self] image in
            self?.didLoad(image)
        }
    }

    func didLoad(_ image: UIImage?) {
        onLoadingFinished()
        guard let image else {
            logger.log("Custom wallpaper photo failed to load", level: .fatal, category: .wallpaper)
            presentPhotoLoadError()
            return
        }
        let viewModel = CustomWallpaperEditorViewModel(image: image,
                                                       wallpaperManager: wallpaperManager,
                                                       windowUUID: windowUUID,
                                                       portraitScreenPixelSize: portraitScreenPixelSize())
        let editor = CustomWallpaperEditorViewController(
            viewModel: viewModel,
            windowUUID: windowUUID,
            onCancel: { [weak self] in
                self?.router.dismiss(animated: true) { self?.finish() }
            },
            onConfirm: { [weak self] result in
                if case .failure(let error) = result {
                    self?.logger.log("Custom wallpaper failed to save",
                                     level: .fatal,
                                     category: .wallpaper,
                                     extra: ["error": error.telemetryDescription])
                    return
                }
                self?.router.dismiss(animated: true) {
                    self?.onWallpaperSet()
                    self?.finish()
                }
            }
        )
        editor.modalPresentationStyle = .overFullScreen
        router.present(editor)
        telemetry.editorShown()
    }

    private func presentPhotoLoadError() {
        let alert = UIAlertController(title: String.Wallpapers.PhotoLoadErrorTitle,
                                      message: String.Wallpapers.PhotoLoadErrorMessage,
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: .OKString, style: .default) { [weak self] _ in
            self?.finish()
        })
        router.navigationController.present(alert, animated: true, completion: nil)
    }

    private func portraitScreenPixelSize() -> CGSize {
        let screen = router.navigationController.topViewController?.view.window?.windowScene?.screen ?? .main
        let size = screen.bounds.size
        let scale = screen.scale
        return CGSize(width: min(size.width, size.height) * scale,
                      height: max(size.width, size.height) * scale)
    }

    private func finish() {
        parentCoordinatorDelegate?.didFinish(from: self)
    }
}
