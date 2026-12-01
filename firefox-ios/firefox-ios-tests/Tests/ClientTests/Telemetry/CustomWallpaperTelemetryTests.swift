// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean
import XCTest

@testable import Client

final class CustomWallpaperTelemetryTests: XCTestCase {
    private var gleanWrapper: MockGleanWrapper!

    override func setUp() {
        super.setUp()
        gleanWrapper = MockGleanWrapper()
    }

    override func tearDown() {
        gleanWrapper = nil
        super.tearDown()
    }

    func test_addPhotoButtonTapped_recordsEvent() throws {
        createSubject().addPhotoButtonTapped()

        try assertRecorded(GleanMetrics.CustomWallpaper.addPhotoButtonTapped)
    }

    func test_editorShown_recordsEvent() throws {
        createSubject().editorShown()

        try assertRecorded(GleanMetrics.CustomWallpaper.editorShown)
    }

    func test_photoLoadFailed_recordsEvent() throws {
        createSubject().photoLoadFailed()

        try assertRecorded(GleanMetrics.CustomWallpaper.photoLoadFailed)
    }

    func test_saveFailed_recordsEvent() throws {
        createSubject().saveFailed()

        try assertRecorded(GleanMetrics.CustomWallpaper.saveFailed)
    }

    // MARK: - Helpers
    private func createSubject() -> CustomWallpaperTelemetry {
        return CustomWallpaperTelemetry(gleanWrapper: gleanWrapper)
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
