// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

@testable import Client

final class MockCustomWallpaperTelemetry: CustomWallpaperTelemetryProtocol {
    private(set) var addPhotoButtonTappedCalled = 0
    private(set) var editorShownCalled = 0
    private(set) var photoLoadFailedCalled = 0
    private(set) var saveFailedCalled = 0

    func addPhotoButtonTapped() {
        addPhotoButtonTappedCalled += 1
    }

    func editorShown() {
        editorShownCalled += 1
    }

    func photoLoadFailed() {
        photoLoadFailedCalled += 1
    }

    func saveFailed() {
        saveFailedCalled += 1
    }
}
