// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean
import XCTest

@testable import Client

final class TabGroupsTelemetryTests: XCTestCase {
    private typealias Metrics = GleanMetrics.TabGroups
    private var gleanWrapper: MockGleanWrapper!
    private var subject: TabGroupsTelemetry!

    override func setUp() {
        super.setUp()
        gleanWrapper = MockGleanWrapper()
        subject = TabGroupsTelemetry(gleanWrapper: gleanWrapper)
    }

    override func tearDown() {
        subject = nil
        gleanWrapper = nil
        super.tearDown()
    }

    func testEditorCancelled_recordsTheCorrespondingFlowWithoutSaving() {
        subject.editorOpened(isEditing: false)
        subject.editorCancelled(isEditing: false)
        subject.editorOpened(isEditing: true)
        subject.editorCancelled(isEditing: true)

        assertEvents([Metrics.creationFlowStarted, Metrics.creationFlowCancelled,
                      Metrics.editFlowStarted, Metrics.editFlowCancelled])
    }

    func testCreated_recordsSourceAndOnlyCountsCustomizedGroupsOnce() {
        subject.created(source: .tabGroupsMenu, customized: false)
        subject.created(source: .openInTabGroup, customized: true)

        assertEvents([Metrics.created, Metrics.created, Metrics.customizedInCreation])
        let extras = gleanWrapper.savedExtras.compactMap { $0 as? Metrics.CreatedExtra }
        XCTAssertEqual(extras.map(\.source), ["tab_groups_menu", "open_in_tab_group"])
    }

    func testDeletionCancelled_recordsNeitherDeletionNorUngrouping() {
        subject.deletionFlowStarted()
        subject.deletionFlowCancelled()

        assertEvents([Metrics.deletionFlowStarted, Metrics.deletionFlowCancelled])
    }

    private func assertEvents(_ expected: [AnyObject], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(gleanWrapper.savedEvents.count, expected.count, file: file, line: line)
        for (event, metric) in zip(gleanWrapper.savedEvents, expected) {
            XCTAssertTrue(event as AnyObject === metric, file: file, line: line)
        }
    }
}
