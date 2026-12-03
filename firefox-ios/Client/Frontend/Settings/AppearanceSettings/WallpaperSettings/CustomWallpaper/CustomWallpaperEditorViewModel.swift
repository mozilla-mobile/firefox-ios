// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import UIKit

@MainActor
final class CustomWallpaperEditorViewModel {
    /// Text and card colors matching the ones used by the wallpapers we upload on the server.
    private enum Constants {
        static let lightColor = 0xFFFFFF
        static let darkColor = 0x000000
    }

    nonisolated static let wallpaperID = "custom"
    nonisolated private static let thumbnailSize = CGSize(width: 200, height: 200)

    let image: UIImage
    let overlayColor = UIColor.black.withAlphaComponent(0.2)
    let maximumZoomMultiplier: CGFloat = 4

    private let luminanceThreshold: CGFloat = 0.5
    private let storageUtility: WallpaperStorageProtocol
    private let wallpaperManager: WallpaperManagerInterface
    private let windowUUID: WindowUUID
    private let portraitScreenPixelSize: CGSize
    private let cropCalculator: WallpaperCropCalculator
    private let luminanceCalculator: ImageLuminanceCalculator
    private var portraitCrop: CGRect?
    private var landscapeCrop: CGRect?
    private var saveTask: Task<CGFloat, Error>?

    init(image: UIImage,
         storageUtility: WallpaperStorageProtocol = WallpaperStorageUtility(),
         wallpaperManager: WallpaperManagerInterface = WallpaperManager(),
         windowUUID: WindowUUID,
         portraitScreenPixelSize: CGSize,
         cropCalculator: WallpaperCropCalculator = WallpaperCropCalculator(),
         luminanceCalculator: ImageLuminanceCalculator = ImageLuminanceCalculator()) {
        self.image = image
        self.storageUtility = storageUtility
        self.wallpaperManager = wallpaperManager
        self.windowUUID = windowUUID
        self.portraitScreenPixelSize = portraitScreenPixelSize
        self.cropCalculator = cropCalculator
        self.luminanceCalculator = luminanceCalculator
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
        cropCalculator.scrollState(for: savedOrDerivedCrop(isLandscape: isLandscape),
                                   imageSize: image.size,
                                   viewportSize: viewportSize)
    }

    /// Renders and saves the custom wallpaper, then sets it as the current wallpaper.
    /// - Parameters:
    ///   - onCommitted: Called on the main actor right before the images are saved, after which the save can't be cancelled.
    ///   - completion: Called with the result, unless the save was cancelled.
    func confirm(currentCrop: CGRect,
                 isLandscape: Bool,
                 onCommitted: @escaping @MainActor @Sendable () -> Void,
                 completion: @escaping @MainActor (Result<Void, Error>) -> Void) {
        save(currentCrop: currentCrop, isLandscape: isLandscape)
        let portraitCrop = savedOrDerivedCrop(isLandscape: false)
        let landscapeCrop = savedOrDerivedCrop(isLandscape: true)
        let portraitScreenPixelSize = self.portraitScreenPixelSize
        let landscapeScreenPixelSize = CGSize(width: portraitScreenPixelSize.height,
                                              height: portraitScreenPixelSize.width)

        let saveTask = Task.detached { [image, cropCalculator, luminanceCalculator, storageUtility, overlayColor] in
            let portrait = cropCalculator.render(image: image,
                                                 crop: portraitCrop,
                                                 pixelSize: portraitScreenPixelSize,
                                                 overlayColor: overlayColor)
            try Task.checkCancellation()
            let landscape = cropCalculator.render(image: image,
                                                  crop: landscapeCrop,
                                                  pixelSize: landscapeScreenPixelSize,
                                                  overlayColor: overlayColor)
            try Task.checkCancellation()
            await MainActor.run { onCommitted() }
            try Task.checkCancellation()
            try Self.saveImages(portrait: portrait, landscape: landscape, using: storageUtility)
            return luminanceCalculator.averageLuminance(of: portrait)
        }
        self.saveTask = saveTask

        Task { [weak self] in
            let result = await saveTask.result
            guard !saveTask.isCancelled else { return }
            switch result {
            case .success(let luminance):
                self?.setCustomWallpaper(luminance: luminance, completion: completion)
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    func cancelConfirm() {
        saveTask?.cancel()
        saveTask = nil
    }

    /// The crop the user set for this orientation or, if they never adjusted it, one derived from the other
    /// orientation's crop (or the whole image) to fit this orientation's screen aspect ratio.
    private func savedOrDerivedCrop(isLandscape: Bool) -> CGRect {
        let savedCrop = isLandscape ? landscapeCrop : portraitCrop
        if let savedCrop { return savedCrop }

        let otherOrientationCrop = (isLandscape ? portraitCrop : landscapeCrop)
            ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        let screenWidth = isLandscape ? portraitScreenPixelSize.height : portraitScreenPixelSize.width
        let screenHeight = isLandscape ? portraitScreenPixelSize.width : portraitScreenPixelSize.height
        return cropCalculator.derivedCrop(from: otherOrientationCrop,
                                          imageSize: image.size,
                                          targetAspectRatio: screenWidth / screenHeight)
    }

    // TODO: FXIOS-17517 - Save the images all or nothing, so a failed write can't leave a mix of old and new images.
    nonisolated private static func saveImages(portrait: UIImage,
                                               landscape: UIImage,
                                               using storageUtility: WallpaperStorageProtocol) throws {
        let wallpaper = Wallpaper(id: wallpaperID, textColor: nil, cardColor: nil, logoTextColor: nil)
        for type in WallpaperImageType.allCases {
            let image = switch type {
            case .iPhonePortrait, .iPadPortrait: portrait
            case .iPhoneLandscape, .iPadLandscape: landscape
            }
            try storageUtility.store(image, withName: wallpaper.fileName(for: type))
        }
        if let thumbnail = portrait.preparingThumbnail(of: thumbnailSize) {
            try storageUtility.store(thumbnail, withName: wallpaper.thumbnailID)
        }
    }

    private func makeWallpaper(luminance: CGFloat) -> Wallpaper {
        let isLight = luminance > luminanceThreshold
        let textColor = UIColor(rgb: isLight ? Constants.darkColor : Constants.lightColor)
        let cardColor = UIColor(rgb: isLight ? Constants.lightColor : Constants.darkColor)
        return Wallpaper(id: Self.wallpaperID, textColor: textColor, cardColor: cardColor, logoTextColor: textColor)
    }

    private func setCustomWallpaper(luminance: CGFloat,
                                    completion: @escaping @MainActor (Result<Void, Error>) -> Void) {
        let wallpaper = makeWallpaper(luminance: luminance)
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
            self?.saveTask = nil
            completion(result)
        }
    }
}
