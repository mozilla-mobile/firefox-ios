// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Redux

final class ModernActionTests: XCTestCase {
    func testActionDescription_noAssociatedValue() {
        let action = FakeReduxModernAction.requestInitialValue
        let expectedDescription = "FakeReduxModernAction.requestInitialValue"

        XCTAssertEqual(action.debugDescription, expectedDescription)
    }

    func testActionDescription_withLabelledAssociatedValue_Literal() {
        let action = FakeReduxModernAction.initialValueLoaded(initialValue: 3)
        let expectedDescription = "FakeReduxModernAction.initialValueLoaded"

        XCTAssertEqual(action.description, expectedDescription)
    }

    func testActionDescription_withLabelledAssociatedValue_Object() {
        let testPayload = FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: .some(2))
        let action = FakeReduxModernAction.complicatedActionLabelledPayload(labelled: testPayload)
        let expectedDescription = "FakeReduxModernAction.complicatedActionLabelledPayload"

        XCTAssertEqual(action.description, expectedDescription)
    }

    func testActionDescription_withUnlabelledAssociatedValueObject() {
        let testPayload = FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: .some(2))
        let action = FakeReduxModernAction.complicatedActionUnlabelledPayload(testPayload)
        let expectedDescription = "FakeReduxModernAction.complicatedActionUnlabelledPayload"

        XCTAssertEqual(action.description, expectedDescription)
    }

    func testActionDescription_withMixedLabelledValue_UnlabelledObject() {
        let testPayload = FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: .some(2))
        let action = FakeReduxModernAction.mixedLabelsPayload1(isPrivate: true, testPayload)
        let expectedDescription = "FakeReduxModernAction.mixedLabelsPayload1"

        XCTAssertEqual(action.description, expectedDescription)
    }

    func testActionDescription_withMixedUnlabelledValue_LabelledObject() {
        let testPayload = FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: .some(2))
        let action = FakeReduxModernAction.mixedLabelsPayload2(false, complicatedPayload: testPayload)
        let expectedDescription = "FakeReduxModernAction.mixedLabelsPayload2"

        XCTAssertEqual(action.description, expectedDescription)
    }

    func testActionDescription_withMixedUnlabelledValue_UnlabelledObject() {
        let testPayload = FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: .some(2))
        let action = FakeReduxModernAction.mixedLabelsPayload3(false, testPayload)
        let expectedDescription = "FakeReduxModernAction.mixedLabelsPayload3"

        XCTAssertEqual(action.description, expectedDescription)
    }

    func testActionDescription_withMixedLabelledValue_LabelledObject() {
        let testPayload = FakeComplicatedPayload(someBool: true, someCount: 4, someOptionalCount: .some(2))
        let action = FakeReduxModernAction.mixedLabelsPayload4(isPrivate: false, complicatedPayload: testPayload)
        let expectedDescription = "FakeReduxModernAction.mixedLabelsPayload4"

        XCTAssertEqual(action.description, expectedDescription)
    }

    func testActionDescription_withNestedObjects() {
        let nestedObject1 = FakeComplicatedPayload(someBool: true, someCount: 1, someOptionalCount: 2)
        let nestedObject2 = Optional.some(FakeComplicatedPayload(someBool: false, someCount: 10, someOptionalCount: 9))
        let fakePayload = FakeNestedComplicatedPayload(
            someString: "TestString",
            nestedComponent: nestedObject1,
            optionalNestedComponent: nestedObject2
        )
        let action = FakeReduxModernAction.nestedObjectPayload(nestedObject: fakePayload)
        let expectedDescription = "FakeReduxModernAction.nestedObjectPayload"

        XCTAssertEqual(action.description, expectedDescription)
    }
}
