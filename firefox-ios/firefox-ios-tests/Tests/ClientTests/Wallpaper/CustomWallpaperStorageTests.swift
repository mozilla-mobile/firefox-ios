// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

final class CustomWallpaperStorageTests: XCTestCase {
    private var storageUtility: MockWallpaperImageStorage!

    override func setUp() {
        super.setUp()
        storageUtility = MockWallpaperImageStorage()
        removeStoredFiles()
    }

    override func tearDown() {
        removeStoredFiles()
        storageUtility = nil
        super.tearDown()
    }

    // MARK: - wallpaper

    func test_wallpaper_hasCustomIdAndNoColors() {
        let subject = createSubject()

        XCTAssertEqual(subject.wallpaper.id, "custom")
        XCTAssertNil(subject.wallpaper.textColor)
        XCTAssertNil(subject.wallpaper.cardColor)
        XCTAssertNil(subject.wallpaper.logoTextColor)
    }

    func test_wallpaper_fileNames_matchAllImageTypes() {
        let subject = createSubject()

        let names = WallpaperImageType.allCases.map { subject.wallpaper.fileName(for: $0) }

        XCTAssertEqual(Set(names), ["custom_iPhone_portrait",
                                    "custom_iPhone_landscape",
                                    "custom_iPad_portrait",
                                    "custom_iPad_landscape"])
    }

    // MARK: - storedWallpaper

    func test_storedWallpaper_filesMissing_returnsNil() {
        let subject = createSubject()

        XCTAssertNil(subject.storedWallpaper)
    }

    func test_storedWallpaper_afterSave_returnsCustomWallpaper() throws {
        let subject = createSubject(storageUtility: WallpaperStorageUtility())

        try subject.save(portrait: makeImage(), landscape: makeImage())

        XCTAssertEqual(subject.storedWallpaper?.id, "custom")
    }

    // MARK: - save

    func test_save_storesPortraitAndLandscapeForEveryImageType() throws {
        let subject = createSubject()
        let portrait = makeImage()
        let landscape = makeImage()

        try subject.save(portrait: portrait, landscape: landscape)

        XCTAssertEqual(storageUtility.storedImages.count, 4)
        XCTAssertTrue(storageUtility.storedImages["custom_iPhone_portrait"] === portrait)
        XCTAssertTrue(storageUtility.storedImages["custom_iPad_portrait"] === portrait)
        XCTAssertTrue(storageUtility.storedImages["custom_iPhone_landscape"] === landscape)
        XCTAssertTrue(storageUtility.storedImages["custom_iPad_landscape"] === landscape)
    }

    func test_save_storageFails_throws() {
        storageUtility.storeError = WallpaperStorageError.failedSavingFile
        let subject = createSubject()

        XCTAssertThrowsError(try subject.save(portrait: makeImage(), landscape: makeImage()))
    }

    // MARK: - Helpers

    private func createSubject(storageUtility: WallpaperImageStoring? = nil) -> CustomWallpaperStorage {
        return CustomWallpaperStorage(storageUtility: storageUtility ?? self.storageUtility)
    }

    private func makeImage() -> UIImage {
        return UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    private func removeStoredFiles() {
        let provider = WallpaperFilePathProvider(with: FileManager.default)
        guard let folder = provider.folderPath(forKey: CustomWallpaperStorage.id) else { return }
        try? FileManager.default.removeItem(at: folder)
    }
}

private final class MockWallpaperImageStorage: WallpaperImageStoring, @unchecked Sendable {
    var storeError: Error?
    private(set) var storedImages = [String: UIImage]()

    func store(_ image: UIImage, withName name: String) throws {
        if let storeError { throw storeError }
        storedImages[name] = image
    }
}
