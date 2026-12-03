// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

@testable import Client

@MainActor
final class CustomWallpaperEditorViewModelTests: XCTestCase {
    private struct TestError: Error {}

    private var storageUtility: MockWallpaperStorageUtility!
    private var wallpaperManager: WallpaperManagerMock!
    private var storedImagesCountWhenCommitted: Int?
    private let calculator = WallpaperCropCalculator()
    private let portraitScreenPixelSize = CGSize(width: 200, height: 400)
    private lazy var image = makeImage(color: .red)

    override func setUp() async throws {
        try await super.setUp()
        storageUtility = MockWallpaperStorageUtility()
        wallpaperManager = WallpaperManagerMock()
    }

    override func tearDown() async throws {
        storageUtility = nil
        wallpaperManager = nil
        storedImagesCountWhenCommitted = nil
        try await super.tearDown()
    }

    // MARK: - confirm

    func test_confirm_savesBothOrientationsAtScreenPixelSize() async {
        let subject = createSubject()

        let result = await confirm(subject, crop: CGRect(x: 0, y: 0, width: 0.5, height: 1), isLandscape: false)

        XCTAssertNoThrow(try result.get())
        XCTAssertEqual(storageUtility.storedImages["custom_iPhone_portrait"]?.size, portraitScreenPixelSize)
        XCTAssertEqual(storageUtility.storedImages["custom_iPad_portrait"]?.size, portraitScreenPixelSize)
        XCTAssertEqual(storageUtility.storedImages["custom_iPhone_landscape"]?.size, CGSize(width: 400, height: 200))
        XCTAssertEqual(storageUtility.storedImages["custom_iPad_landscape"]?.size, CGSize(width: 400, height: 200))
    }

    func test_confirm_callsOnCommittedBeforeSavingImages() async {
        let subject = createSubject()

        _ = await withCheckedContinuation { continuation in
            subject.confirm(currentCrop: CGRect(x: 0, y: 0, width: 1, height: 1),
                            isLandscape: false,
                            onCommitted: { [weak self] in
                                self?.storedImagesCountWhenCommitted = self?.storageUtility.storedImages.count
                            },
                            completion: { continuation.resume(returning: $0) })
        }

        XCTAssertEqual(storedImagesCountWhenCommitted, 0)
    }

    func test_confirm_savesThumbnail() async {
        let subject = createSubject()

        let result = await confirm(subject, crop: CGRect(x: 0, y: 0, width: 1, height: 1), isLandscape: false)

        XCTAssertNoThrow(try result.get())
        XCTAssertNotNil(storageUtility.storedImages["custom_thumbnail"])
    }

    func test_confirm_success_setsCustomWallpaper() async {
        let subject = createSubject()

        let result = await confirm(subject, crop: CGRect(x: 0, y: 0, width: 1, height: 1), isLandscape: true)

        XCTAssertNoThrow(try result.get())
        XCTAssertEqual(wallpaperManager.setCurrentWallpaperCallCount, 1)
        XCTAssertEqual(wallpaperManager.currentWallpaper.id, CustomWallpaperEditorViewModel.wallpaperID)
    }

    func test_confirm_lightImage_setsBlackTextAndWhiteCard() async {
        let subject = createSubject(image: makeImage(color: .white))

        _ = await confirm(subject, crop: CGRect(x: 0, y: 0, width: 1, height: 1), isLandscape: false)

        let wallpaper = wallpaperManager.currentWallpaper
        XCTAssertEqual(wallpaper.textColor?.hexString, "#000000")
        XCTAssertEqual(wallpaper.logoTextColor?.hexString, "#000000")
        XCTAssertEqual(wallpaper.cardColor?.hexString, "#FFFFFF")
    }

    func test_confirm_darkImage_setsWhiteTextAndBlackCard() async {
        let subject = createSubject(image: makeImage(color: .black))

        _ = await confirm(subject, crop: CGRect(x: 0, y: 0, width: 1, height: 1), isLandscape: false)

        let wallpaper = wallpaperManager.currentWallpaper
        XCTAssertEqual(wallpaper.textColor?.hexString, "#FFFFFF")
        XCTAssertEqual(wallpaper.logoTextColor?.hexString, "#FFFFFF")
        XCTAssertEqual(wallpaper.cardColor?.hexString, "#000000")
    }

    func test_confirm_storageFails_returnsFailureAndDoesNotSetWallpaper() async {
        storageUtility.storeError = TestError()
        let subject = createSubject()

        let result = await confirm(subject, crop: CGRect(x: 0, y: 0, width: 1, height: 1), isLandscape: false)

        XCTAssertThrowsError(try result.get())
        XCTAssertEqual(wallpaperManager.setCurrentWallpaperCallCount, 0)
    }

    func test_confirm_setWallpaperFails_returnsFailure() async {
        wallpaperManager.setCurrentWallpaperResult = .failure(TestError())
        let subject = createSubject()

        let result = await confirm(subject, crop: CGRect(x: 0, y: 0, width: 1, height: 1), isLandscape: false)

        XCTAssertThrowsError(try result.get())
    }

    // MARK: - cancelConfirm

    func test_cancelConfirm_whileSaving_doesNotCompleteOrSetWallpaper() async {
        let subject = createSubject()
        let completionExpectation = expectation(description: "completion not called")
        completionExpectation.isInverted = true

        subject.confirm(currentCrop: CGRect(x: 0, y: 0, width: 1, height: 1),
                        isLandscape: false,
                        onCommitted: {},
                        completion: { _ in completionExpectation.fulfill() })
        subject.cancelConfirm()

        await fulfillment(of: [completionExpectation], timeout: 1)
        XCTAssertEqual(wallpaperManager.setCurrentWallpaperCallCount, 0)
    }

    // MARK: - scrollState

    func test_scrollState_orientationNotAdjusted_usesCropDerivedFromAdjustedOne() {
        let subject = createSubject()
        let landscapeViewport = CGSize(width: 400, height: 200)
        let portraitCrop = CGRect(x: 0.25, y: 0.1, width: 0.25, height: 0.5)
        subject.save(currentCrop: portraitCrop, isLandscape: false)
        let derived = calculator.derivedCrop(from: portraitCrop,
                                             imageSize: image.size,
                                             targetAspectRatio: 2)
        let expected = calculator.scrollState(for: derived, imageSize: image.size, viewportSize: landscapeViewport)

        let result = subject.scrollState(isLandscape: true, viewportSize: landscapeViewport)

        XCTAssertEqual(result.zoomScale, expected.zoomScale, accuracy: 0.0001)
        XCTAssertEqual(result.contentOffset.x, expected.contentOffset.x, accuracy: 0.01)
        XCTAssertEqual(result.contentOffset.y, expected.contentOffset.y, accuracy: 0.01)
    }

    func test_scrollState_orientationAdjusted_restoresSavedCrop() {
        let subject = createSubject()
        let viewport = CGSize(width: 400, height: 200)
        let crop = CGRect(x: 0.1, y: 0.2, width: 0.4, height: 0.4)
        subject.save(currentCrop: crop, isLandscape: true)
        let expected = calculator.scrollState(for: crop, imageSize: image.size, viewportSize: viewport)

        let result = subject.scrollState(isLandscape: true, viewportSize: viewport)

        XCTAssertEqual(result.zoomScale, expected.zoomScale, accuracy: 0.0001)
        XCTAssertEqual(result.contentOffset.x, expected.contentOffset.x, accuracy: 0.01)
    }

    // MARK: - Helpers

    private func createSubject(image: UIImage? = nil) -> CustomWallpaperEditorViewModel {
        return CustomWallpaperEditorViewModel(image: image ?? self.image,
                                              storageUtility: storageUtility,
                                              wallpaperManager: wallpaperManager,
                                              windowUUID: .XCTestDefaultUUID,
                                              portraitScreenPixelSize: portraitScreenPixelSize,
                                              cropCalculator: calculator)
    }

    private func makeImage(color: UIColor) -> UIImage {
        return UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        }
    }

    private func confirm(_ subject: CustomWallpaperEditorViewModel,
                         crop: CGRect,
                         isLandscape: Bool) async -> Result<Void, Error> {
        await withCheckedContinuation { continuation in
            subject.confirm(currentCrop: crop,
                            isLandscape: isLandscape,
                            onCommitted: {},
                            completion: { continuation.resume(returning: $0) })
        }
    }
}
