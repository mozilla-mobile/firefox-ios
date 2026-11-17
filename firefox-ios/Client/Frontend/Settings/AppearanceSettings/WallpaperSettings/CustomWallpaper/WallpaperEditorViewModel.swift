// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import CoreImage.CIFilterBuiltins
import Foundation
import Shared
import UIKit

@MainActor
final class WallpaperEditorViewModel {
    private enum Constants {
        static let overlayAlpha: CGFloat = 0.3
        static let lightButtonsLuminanceThreshold: CGFloat = 0.5
    }

    let image: UIImage
    let overlayColor = UIColor.black.withAlphaComponent(Constants.overlayAlpha)
    let maximumZoomMultiplier: CGFloat = 4
    let buttonsUserInterfaceStyle: UIUserInterfaceStyle

    private let storage: CustomWallpaperStoring
    private let wallpaperManager: WallpaperManagerInterface
    private let windowUUID: WindowUUID
    private let portraitPixelSize: CGSize
    private let cropCalculator: WallpaperCropCalculator
    private var portraitCrop: CGRect?
    private var landscapeCrop: CGRect?
    private var saveTask: Task<Void, Error>?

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
        let dimmedLuminance = Self.averageLuminance(of: image) * (1 - Constants.overlayAlpha)
        buttonsUserInterfaceStyle = dimmedLuminance > Constants.lightButtonsLuminanceThreshold ? .light : .dark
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
        let portraitCrop = resolvedCrop(isLandscape: false)
        let landscapeCrop = resolvedCrop(isLandscape: true)
        let landscapePixelSize = CGSize(width: portraitPixelSize.height, height: portraitPixelSize.width)

        let saveTask = Task.detached { [image, cropCalculator, storage, portraitPixelSize, overlayColor] in
            let portrait = cropCalculator.render(image: image,
                                                 crop: portraitCrop,
                                                 pixelSize: portraitPixelSize,
                                                 overlayColor: overlayColor)
            try Task.checkCancellation()
            let landscape = cropCalculator.render(image: image,
                                                  crop: landscapeCrop,
                                                  pixelSize: landscapePixelSize,
                                                  overlayColor: overlayColor)
            try Task.checkCancellation()
            try storage.save(portrait: portrait, landscape: landscape)
        }
        self.saveTask = saveTask

        Task { [weak self] in
            let result = await saveTask.result
            guard !saveTask.isCancelled else { return }
            switch result {
            case .success:
                self?.setCustomWallpaper(completion: completion)
            case .failure:
                completion(result)
            }
        }
    }

    func cancelConfirm() {
        saveTask?.cancel()
        saveTask = nil
    }

    private func resolvedCrop(isLandscape: Bool) -> CGRect {
        if let stored = isLandscape ? landscapeCrop : portraitCrop { return stored }
        let other = (isLandscape ? portraitCrop : landscapeCrop) ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        let aspectRatio = isLandscape ? portraitPixelSize.height / portraitPixelSize.width
                                      : portraitPixelSize.width / portraitPixelSize.height
        return cropCalculator.derivedCrop(from: other, imageSize: image.size, targetAspectRatio: aspectRatio)
    }

    private func setCustomWallpaper(completion: @escaping @MainActor (Result<Void, Error>) -> Void) {
        let wallpaper = storage.wallpaper
        wallpaperManager.setCurrentWallpaper(to: wallpaper) { [weak self, windowUUID] result in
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
            guard self?.saveTask != nil else { return }
            self?.saveTask = nil
            completion(result)
        }
    }

    private static func averageLuminance(of image: UIImage) -> CGFloat {
        guard let ciImage = CIImage(image: image) else { return 0 }
        let filter = CIFilter.areaAverage()
        filter.inputImage = ciImage
        filter.extent = ciImage.extent
        guard let output = filter.outputImage else { return 0 }
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(output,
                                                                  toBitmap: &pixel,
                                                                  rowBytes: 4,
                                                                  bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                                                                  format: .RGBA8,
                                                                  colorSpace: nil)
        return (0.2126 * CGFloat(pixel[0]) + 0.7152 * CGFloat(pixel[1]) + 0.0722 * CGFloat(pixel[2])) / 255
    }
}
