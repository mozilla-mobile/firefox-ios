// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import Shared
import UIKit

@MainActor
final class WallpaperEditorViewModel {
    let image: UIImage
    private let storage: CustomWallpaperStoring
    private let wallpaperManager: WallpaperManagerInterface
    private let windowUUID: WindowUUID
    private let portraitPixelSize: CGSize
    private let cropCalculator: WallpaperCropCalculator
    private var portraitCrop: CGRect?
    private var landscapeCrop: CGRect?

    var maximumZoomMultiplier: CGFloat { 4 }

    init(image: UIImage,
         storage: CustomWallpaperStoring = CustomWallpaperStorage(),
         wallpaperManager: WallpaperManagerInterface = WallpaperManager(),
         windowUUID: WindowUUID,
         portraitPixelSize: CGSize,
         cropCalculator: WallpaperCropCalculator = WallpaperCropCalculator()) {
        self.image = image
        self.storage = storage
        self.wallpaperManager = wallpaperManager
        self.windowUUID = windowUUID
        self.portraitPixelSize = portraitPixelSize
        self.cropCalculator = cropCalculator
    }

    func minimumZoomScale(viewportSize: CGSize) -> CGFloat {
        cropCalculator.minimumZoomScale(imageSize: image.size, viewportSize: viewportSize)
    }

    func crop(zoomScale: CGFloat, contentOffset: CGPoint, viewportSize: CGSize) -> CGRect {
        cropCalculator.normalizedCrop(imageSize: image.size,
                                      viewportSize: viewportSize,
                                      zoomScale: zoomScale,
                                      contentOffset: contentOffset)
    }

    func save(currentCrop: CGRect, isLandscape: Bool) {
        if isLandscape {
            landscapeCrop = currentCrop
        } else {
            portraitCrop = currentCrop
        }
    }

    func scrollState(isLandscape: Bool, viewportSize: CGSize) -> (zoomScale: CGFloat, contentOffset: CGPoint) {
        cropCalculator.scrollState(for: resolvedCrop(isLandscape: isLandscape),
                                   imageSize: image.size,
                                   viewportSize: viewportSize)
    }

    func confirm(currentCrop: CGRect,
                 isLandscape: Bool,
                 completion: @escaping @MainActor (Result<Void, Error>) -> Void) {
        save(currentCrop: currentCrop, isLandscape: isLandscape)
        let image = image
        let calculator = cropCalculator
        let storage = storage
        let portraitCrop = resolvedCrop(isLandscape: false)
        let landscapeCrop = resolvedCrop(isLandscape: true)
        let portraitSize = portraitPixelSize
        let landscapeSize = CGSize(width: portraitPixelSize.height, height: portraitPixelSize.width)

        Task { [weak self] in
            let saveResult: Result<Void, Error> = await Task.detached {
                Result {
                    try storage.save(
                        portrait: calculator.render(image: image, crop: portraitCrop, pixelSize: portraitSize),
                        landscape: calculator.render(image: image, crop: landscapeCrop, pixelSize: landscapeSize)
                    )
                }
            }.value

            switch saveResult {
            case .success:
                self?.setCustomWallpaper(completion: completion)
            case .failure:
                completion(saveResult)
            }
        }
    }

    private func resolvedCrop(isLandscape: Bool) -> CGRect {
        if let stored = isLandscape ? landscapeCrop : portraitCrop { return stored }
        guard let other = isLandscape ? portraitCrop : landscapeCrop else {
            return derivedCrop(from: CGRect(x: 0, y: 0, width: 1, height: 1), isLandscape: isLandscape)
        }
        return derivedCrop(from: other, isLandscape: isLandscape)
    }

    private func derivedCrop(from crop: CGRect, isLandscape: Bool) -> CGRect {
        let aspectRatio = isLandscape ? portraitPixelSize.height / portraitPixelSize.width
                                      : portraitPixelSize.width / portraitPixelSize.height
        return cropCalculator.derivedCrop(from: crop, imageSize: image.size, targetAspectRatio: aspectRatio)
    }

    private func setCustomWallpaper(completion: @escaping @MainActor (Result<Void, Error>) -> Void) {
        let wallpaper = storage.wallpaper
        wallpaperManager.setCurrentWallpaper(to: wallpaper) { [windowUUID] result in
            if case .success = result {
                TelemetryWrapper.recordEvent(
                    category: .action,
                    method: .tap,
                    object: .wallpaperSettings,
                    value: .wallpaperSelected,
                    extras: [
                        TelemetryWrapper.EventExtraKey.wallpaperName.rawValue: wallpaper.id,
                        TelemetryWrapper.EventExtraKey.wallpaperType.rawValue: "custom"
                    ]
                )
                store.dispatch(WallpaperAction(wallpaperConfiguration: WallpaperConfiguration(wallpaper: wallpaper),
                                               windowUUID: windowUUID,
                                               actionType: WallpaperActionType.wallpaperSelected))
            }
            completion(result)
        }
    }
}
