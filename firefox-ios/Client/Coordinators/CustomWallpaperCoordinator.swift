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
    private let onWallpaperSet: @MainActor () -> Void

    init(router: Router,
         windowUUID: WindowUUID,
         wallpaperManager: WallpaperManagerInterface = WallpaperManager(),
         imageLoader: PickedImageLoading = PickedImageLoader(),
         parentCoordinatorDelegate: ParentCoordinatorDelegate?,
         onWallpaperSet: @escaping @MainActor () -> Void) {
        self.windowUUID = windowUUID
        self.wallpaperManager = wallpaperManager
        self.imageLoader = imageLoader
        self.parentCoordinatorDelegate = parentCoordinatorDelegate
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
            finish()
            return
        }
        imageLoader.loadImage(from: results) { [weak self] image in
            self?.didLoad(image)
        }
    }

    func didLoad(_ image: UIImage?) {
        guard let image else {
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
                guard case .success = result else { return }
                self?.router.dismiss(animated: true) {
                    self?.onWallpaperSet()
                    self?.finish()
                }
            }
        )
        editor.modalPresentationStyle = .overFullScreen
        presentAfterCurrentTransition(editor)
    }

    private func presentPhotoLoadError() {
        let alert = UIAlertController(title: String.Wallpapers.PhotoLoadErrorTitle,
                                      message: String.Wallpapers.PhotoLoadErrorMessage,
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: .OKString, style: .default))
        presentAfterCurrentTransition(alert) { [weak self] in
            self?.finish()
        }
    }

    private func presentAfterCurrentTransition(_ viewController: UIViewController, completion: (() -> Void)? = nil) {
        guard let transitionCoordinator = router.navigationController.transitionCoordinator else {
            router.present(viewController, animated: true, completion: completion)
            return
        }
        transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in
            self?.router.present(viewController, animated: true, completion: completion)
        }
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
