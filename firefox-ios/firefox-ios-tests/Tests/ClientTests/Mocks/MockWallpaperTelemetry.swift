// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

@testable import Client

final class MockWallpaperTelemetry: WallpaperTelemetryProtocol {
    private(set) var customAddPhotoButtonTappedCalled = 0
    private(set) var customEditorShownCalled = 0
    private(set) var customPhotoLoadFailedCalled = 0
    private(set) var customSaveFailedCalled = 0

    func customAddPhotoButtonTapped() {
        customAddPhotoButtonTappedCalled += 1
    }

    func customEditorShown() {
        customEditorShownCalled += 1
    }

    func customPhotoLoadFailed() {
        customPhotoLoadFailedCalled += 1
    }

    func customSaveFailed() {
        customSaveFailedCalled += 1
    }
}
