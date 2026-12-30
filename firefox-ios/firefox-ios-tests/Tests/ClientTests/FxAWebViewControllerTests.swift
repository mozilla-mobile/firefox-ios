// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

@MainActor
final class FxAWebViewControllerTests: XCTestCase {
    func testDeinit_whenViewWasNeverLoaded_releasesWithoutCrashing() {
        weak var weakSubject: FxAWebViewController?

        autoreleasepool {
            let subject = createSubject()
            weakSubject = subject
            XCTAssertFalse(subject.isViewLoaded)
        }

        XCTAssertNil(weakSubject)
    }

    private func createSubject() -> FxAWebViewController {
        let pairingURL = URL(string: "https://accounts.firefox.com/pair?v=2#channel_id=id&channel_key=key")!
        return FxAWebViewController(
            pageType: .pairingV2(url: pairingURL),
            profile: makeProfile(),
            dismissalStyle: .dismiss,
            deepLinkParams: FxALaunchParams(entrypoint: .fxaDeepLinkNavigation, query: [:])
        )
    }
}
