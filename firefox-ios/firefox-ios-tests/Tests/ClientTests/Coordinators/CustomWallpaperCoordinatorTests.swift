// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import Common
import PhotosUI
import TestKit

@testable import Client

@MainActor
final class CustomWallpaperCoordinatorTests: XCTestCase {
    private var navigationController: MockNavigationController!
    private var router: MockRouter!
    private var parentCoordinator: MockParentCoordinator!
    private var wallpaperManager: WallpaperManagerMock!
    private var telemetry: MockCustomWallpaperTelemetry!
    private var logger: MockLogger!
    private var loadingFinishedCount = 0

    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        navigationController = MockNavigationController()
        router = MockRouter(navigationController: navigationController)
        parentCoordinator = MockParentCoordinator()
        wallpaperManager = WallpaperManagerMock()
        telemetry = MockCustomWallpaperTelemetry()
        logger = MockLogger()
        loadingFinishedCount = 0
    }

    override func tearDown() async throws {
        navigationController = nil
        router = nil
        parentCoordinator = nil
        wallpaperManager = nil
        telemetry = nil
        logger = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    // MARK: - start

    func test_start_addsPhotoPickerChildAndPresentsPicker() {
        let subject = createSubject()

        subject.start()

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is PhotoPickerCoordinator)
        XCTAssertEqual(router.presentCalled, 1)
        XCTAssertTrue(router.presentedViewController is PHPickerViewController)
    }

    func test_start_calledTwice_addsSinglePhotoPickerChild() {
        let subject = createSubject()

        subject.start()
        subject.start()

        XCTAssertEqual(subject.childCoordinators.count, 1)
    }

    // MARK: - picker results

    func test_pickerDismissedWithoutResults_finishesWithoutPresentingEditor() {
        let subject = createSubject()

        subject.start()
        router.savedCompletion?()

        XCTAssertEqual(parentCoordinator.didFinishCalled, 1)
        XCTAssertEqual(router.presentCalled, 1)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
        XCTAssertEqual(loadingFinishedCount, 1)
    }

    func test_start_doesNotFinishLoading() {
        let subject = createSubject()

        subject.start()

        XCTAssertEqual(loadingFinishedCount, 0)
    }

    // MARK: - didLoad

    func test_didLoad_withNilImage_presentsErrorAlertWithoutRouter() {
        let subject = createSubject()

        subject.didLoad(nil)

        XCTAssertEqual(navigationController.presentCalled, 1)
        XCTAssertTrue(navigationController.presentedViewController is UIAlertController)
        XCTAssertEqual(router.presentCalled, 0)
        XCTAssertEqual(parentCoordinator.didFinishCalled, 0)
        XCTAssertEqual(loadingFinishedCount, 1)
    }

    func test_didLoad_withImage_presentsEditorOverFullScreen() {
        let subject = createSubject()

        subject.didLoad(UIImage())

        XCTAssertEqual(router.presentCalled, 1)
        XCTAssertTrue(router.presentedViewController is CustomWallpaperEditorViewController)
        XCTAssertEqual(router.presentedViewController?.modalPresentationStyle, .overFullScreen)
        XCTAssertEqual(parentCoordinator.didFinishCalled, 0)
        XCTAssertEqual(loadingFinishedCount, 1)
    }

    func test_didLoad_withNilImage_logsFatalError() {
        let subject = createSubject()

        subject.didLoad(nil)

        XCTAssertEqual(logger.savedLevel, .fatal)
        XCTAssertEqual(logger.savedCategory, .wallpaper)
        XCTAssertEqual(telemetry.editorShownCalled, 0)
    }

    func test_didLoad_withImage_recordsEditorShown() {
        let subject = createSubject()

        subject.didLoad(UIImage())

        XCTAssertEqual(telemetry.editorShownCalled, 1)
        XCTAssertNil(logger.savedLevel)
    }

    // MARK: - Helpers
    private func createSubject(file: StaticString = #filePath,
                               line: UInt = #line) -> CustomWallpaperCoordinator {
        let subject = CustomWallpaperCoordinator(router: router,
                                                 windowUUID: .XCTestDefaultUUID,
                                                 wallpaperManager: wallpaperManager,
                                                 imageLoader: MockPickedImageLoader(),
                                                 telemetry: telemetry,
                                                 logger: logger,
                                                 parentCoordinatorDelegate: parentCoordinator,
                                                 onLoadingFinished: { [weak self] in
                                                     self?.loadingFinishedCount += 1
                                                 },
                                                 onWallpaperSet: {})
        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }
}

private final class MockPickedImageLoader: PickedImageLoading {
    var image: UIImage?

    func loadImage(from results: [PHPickerResult], completion: @escaping @MainActor (UIImage?) -> Void) {
        let image = image
        Task { @MainActor in completion(image) }
    }
}
