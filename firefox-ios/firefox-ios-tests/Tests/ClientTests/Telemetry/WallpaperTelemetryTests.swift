// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean
import XCTest

@testable import Client

final class WallpaperTelemetryTests: XCTestCase {
    private var gleanWrapper: MockGleanWrapper!

    override func setUp() {
        super.setUp()
        gleanWrapper = MockGleanWrapper()
    }

    override func tearDown() {
        gleanWrapper = nil
        super.tearDown()
    }

    func test_customAddPhotoButtonTapped_recordsEvent() throws {
        createSubject().customAddPhotoButtonTapped()

        try assertRecorded(GleanMetrics.CustomWallpaper.addPhotoButtonTapped)
    }

    func test_customEditorShown_recordsEvent() throws {
        createSubject().customEditorShown()

        try assertRecorded(GleanMetrics.CustomWallpaper.editorShown)
    }

    func test_customPhotoLoadFailed_recordsEvent() throws {
        createSubject().customPhotoLoadFailed()

        try assertRecorded(GleanMetrics.CustomWallpaper.photoLoadFailed)
    }

    func test_customSaveFailed_recordsEvent() throws {
        createSubject().customSaveFailed()

        try assertRecorded(GleanMetrics.CustomWallpaper.saveFailed)
    }

    // MARK: - Helpers
    private func createSubject() -> WallpaperTelemetry {
        return WallpaperTelemetry(gleanWrapper: gleanWrapper)
    }

    private func assertRecorded(_ event: EventMetricType<NoExtras>,
                                file: StaticString = #filePath,
                                line: UInt = #line) throws {
        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<NoExtras>,
                                        file: file,
                                        line: line)
        XCTAssertEqual(gleanWrapper.recordEventNoExtraCalled, 1, file: file, line: line)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)", file: file, line: line)
    }
}
