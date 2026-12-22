// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
@testable import Common

final class LaunchArgumentsTests: XCTestCase {
    func testOpenURLs_withoutArgument_returnsEmpty() {
        let result = LaunchArguments.openURLs(in: [LaunchArguments.Test, LaunchArguments.SkipIntro])

        XCTAssertEqual(result, [])
    }

    func testOpenURLs_withDeepLink_returnsURL() {
        let url = "fennec://deep-link?url=settings/theme"

        let result = LaunchArguments.openURLs(in: [LaunchArguments.Test, LaunchArguments.OpenURL + url])

        XCTAssertEqual(result, [URL(string: url)])
    }

    func testOpenURLs_withSeveralArguments_keepsOrder() {
        let first = "fennec://deep-link?url=homepanel/new-private-tab"
        let second = "fennec://open-url?url=https%3A%2F%2Fexample.com&private=true"

        let result = LaunchArguments.openURLs(in: [LaunchArguments.OpenURL + first,
                                                   LaunchArguments.SkipIntro,
                                                   LaunchArguments.OpenURL + second])

        XCTAssertEqual(result, [URL(string: first), URL(string: second)])
    }

    func testOpenURLs_withInvalidURL_skipsIt() {
        let result = LaunchArguments.openURLs(in: [LaunchArguments.OpenURL,
                                                   LaunchArguments.OpenURL + "not a url"])

        XCTAssertEqual(result, [])
    }
}
