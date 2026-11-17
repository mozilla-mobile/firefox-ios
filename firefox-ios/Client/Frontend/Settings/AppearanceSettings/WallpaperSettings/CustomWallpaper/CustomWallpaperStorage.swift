// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

protocol CustomWallpaperStoring: Sendable {
    var wallpaper: Wallpaper { get }
    var storedWallpaper: Wallpaper? { get }

    func save(portrait: UIImage, landscape: UIImage) throws
}

protocol WallpaperImageStoring: Sendable {
    func store(_ image: UIImage, withName name: String) throws
}

extension WallpaperStorageUtility: WallpaperImageStoring {}

struct CustomWallpaperStorage: CustomWallpaperStoring {
    static let id = "custom"

    private let storageUtility: WallpaperImageStoring

    init(storageUtility: WallpaperImageStoring = WallpaperStorageUtility()) {
        self.storageUtility = storageUtility
    }

    var wallpaper: Wallpaper {
        Wallpaper(id: Self.id, textColor: nil, cardColor: nil, logoTextColor: nil)
    }

    var storedWallpaper: Wallpaper? {
        wallpaper.needsToFetchResources ? nil : wallpaper
    }

    func save(portrait: UIImage, landscape: UIImage) throws {
        let wallpaper = wallpaper
        for type in WallpaperImageType.allCases {
            let image = switch type {
            case .iPhonePortrait, .iPadPortrait: portrait
            case .iPhoneLandscape, .iPadLandscape: landscape
            }
            try storageUtility.store(image, withName: wallpaper.fileName(for: type))
        }
    }
}
