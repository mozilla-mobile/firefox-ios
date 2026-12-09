// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Redux

final class ModernActionTests: XCTestCase {
    func testDescription_noAssociatedValue() {
        let action = FakeReduxModernAction.requestInitialValue
        let expectedDescription = "<FakeReduxModernAction> Type: requestInitialValue"

        XCTAssertEqual(action.description, expectedDescription)
        XCTAssertEqual(action.debugDescription, expectedDescription)
    }

    func testCaseName_returnsCaseWithoutPayload() {
        XCTAssertEqual(FakeReduxModernAction.requestInitialValue.caseName, "requestInitialValue")
        XCTAssertEqual(FakeReduxModernAction.initialValueLoaded(initialValue: 3).caseName, "initialValueLoaded")
        XCTAssertEqual(FakeReduxModernAction.mixedLabelsPayload3(true, FakeComplicatedPayload(
            someBool: true,
            someCount: 1,
            someOptionalCount: nil
        )).caseName, "mixedLabelsPayload3")
    }

    func testDescription_withAssociatedValue_dropsPayload() {
        let action = FakeReduxModernAction.initialValueLoaded(initialValue: 3)
        let expectedDescription = "<FakeReduxModernAction> Type: initialValueLoaded"

        XCTAssertEqual(action.description, expectedDescription)
        XCTAssertEqual(action.debugDescription, expectedDescription)
    }

    func testDescription_withLabelledObjectPayload_dropsPayload() {
        let payload = FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: 2)
        let action = FakeReduxModernAction.complicatedActionLabelledPayload(labelled: payload)
        let expectedDescription = "<FakeReduxModernAction> Type: complicatedActionLabelledPayload"

        XCTAssertEqual(action.description, expectedDescription)
        XCTAssertEqual(action.debugDescription, expectedDescription)
    }

    func testDescription_withUnlabelledObjectPayload_dropsPayload() {
        let payload = FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: 2)
        let action = FakeReduxModernAction.complicatedActionUnlabelledPayload(payload)

        XCTAssertEqual(action.description, "<FakeReduxModernAction> Type: complicatedActionUnlabelledPayload")
    }

    func testDescription_withMixedLabelsPayload_dropsPayload() {
        let payload = FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: nil)
        let action = FakeReduxModernAction.mixedLabelsPayload1(isPrivate: true, payload)

        XCTAssertEqual(action.description, "<FakeReduxModernAction> Type: mixedLabelsPayload1")
    }

    func testDescription_withNestedObjectPayload_dropsPayload() {
        let nested = FakeNestedComplicatedPayload(
            someString: "secret",
            nestedComponent: FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: 2),
            optionalNestedComponent: nil
        )
        let action = FakeReduxModernAction.nestedObjectPayload(nestedObject: nested)

        XCTAssertEqual(action.description, "<FakeReduxModernAction> Type: nestedObjectPayload")
        XCTAssertFalse(action.description.contains("secret"))
    }
}
