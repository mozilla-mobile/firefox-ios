// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean

protocol CustomWallpaperTelemetryProtocol {
    func addPhotoButtonTapped()
    func editorShown()
    func photoLoadFailed()
    func saveFailed()
}

struct CustomWallpaperTelemetry: CustomWallpaperTelemetryProtocol {
    private let gleanWrapper: GleanWrapper

    init(gleanWrapper: GleanWrapper = DefaultGleanWrapper()) {
        self.gleanWrapper = gleanWrapper
    }

    func addPhotoButtonTapped() {
        gleanWrapper.recordEvent(for: GleanMetrics.CustomWallpaper.addPhotoButtonTapped)
    }

    func editorShown() {
        gleanWrapper.recordEvent(for: GleanMetrics.CustomWallpaper.editorShown)
    }

    func photoLoadFailed() {
        gleanWrapper.recordEvent(for: GleanMetrics.CustomWallpaper.photoLoadFailed)
    }

    func saveFailed() {
        gleanWrapper.recordEvent(for: GleanMetrics.CustomWallpaper.saveFailed)
    }
}
