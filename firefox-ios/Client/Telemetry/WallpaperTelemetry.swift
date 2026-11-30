// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean

protocol WallpaperTelemetryProtocol {
    func customAddPhotoButtonTapped()
    func customEditorShown()
    func customPhotoLoadFailed()
    func customSaveFailed()
}

struct WallpaperTelemetry: WallpaperTelemetryProtocol {
    private let gleanWrapper: GleanWrapper

    init(gleanWrapper: GleanWrapper = DefaultGleanWrapper()) {
        self.gleanWrapper = gleanWrapper
    }

    func customAddPhotoButtonTapped() {
        gleanWrapper.recordEvent(for: GleanMetrics.CustomWallpaper.addPhotoButtonTapped)
    }

    func customEditorShown() {
        gleanWrapper.recordEvent(for: GleanMetrics.CustomWallpaper.editorShown)
    }

    func customPhotoLoadFailed() {
        gleanWrapper.recordEvent(for: GleanMetrics.CustomWallpaper.photoLoadFailed)
    }

    func customSaveFailed() {
        gleanWrapper.recordEvent(for: GleanMetrics.CustomWallpaper.saveFailed)
    }
}
