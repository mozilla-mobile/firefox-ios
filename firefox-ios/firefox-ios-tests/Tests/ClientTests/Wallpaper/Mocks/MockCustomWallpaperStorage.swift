// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

@testable import Client

final class MockCustomWallpaperStorage: CustomWallpaperStoring, @unchecked Sendable {
    var wallpaper = CustomWallpaperStorage().wallpaper
    var storedWallpaper: Wallpaper?
    var saveError: Error?
    private(set) var saveCallCount = 0
    private(set) var savedPortrait: UIImage?
    private(set) var savedLandscape: UIImage?

    func save(portrait: UIImage, landscape: UIImage) throws {
        saveCallCount += 1
        if let saveError { throw saveError }
        savedPortrait = portrait
        savedLandscape = landscape
    }
}
