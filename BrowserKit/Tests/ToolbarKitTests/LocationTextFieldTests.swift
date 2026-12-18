// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import TestKit
import UIKit
import XCTest
@testable import ToolbarKit

@MainActor
final class LocationTextFieldTests: XCTestCase {
    func testInit_doesNotLeak() {
        _ = createSubject()
    }

    private func createSubject(file: StaticString = #filePath, line: UInt = #line) -> LocationTextField {
        let subject = LocationTextField(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }
}
