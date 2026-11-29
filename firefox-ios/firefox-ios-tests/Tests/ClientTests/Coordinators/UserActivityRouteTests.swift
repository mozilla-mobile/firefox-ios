// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import CoreSpotlight

@testable import Client

@MainActor
final class UserActivityRouteTests: XCTestCase {
    // Test the Route initializer with a Siri shortcut user activity.
    func testSiriShortcutUserActivity() {
        let subject = createSubject()
        let userActivity = NSUserActivity(activityType: SiriShortcuts.activityType.openURL.rawValue)

        let route = subject.makeRoute(userActivity: userActivity)

        switch route {
        case .search(let url, let isPrivate, _):
            XCTAssertFalse(isPrivate)
            XCTAssertNil(url)
        default:
            XCTFail("route was not of expected type")
        }
    }

    // Test the Route initializer with a deep link user activity.
    func testDeepLinkUserActivity() {
        let subject = createSubject()
        let userActivity = NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
        userActivity.webpageURL = URL(string: "https://www.example.com")

        let route = subject.makeRoute(userActivity: userActivity)

        switch route {
        case .search(let url, let isPrivate, _):
            XCTAssertFalse(isPrivate)
            XCTAssertEqual(url?.absoluteString, "https://www.example.com")
        default:
            XCTFail("route was not of expected type")
        }
    }

    // Test the Route initializer with a CoreSpotlight user activity.
    func testCoreSpotlightUserActivity() {
        let subject = createSubject()
        let userActivity = NSUserActivity(activityType: CSSearchableItemActionType)
        userActivity.userInfo = [CSSearchableItemActivityIdentifier: "https://www.example.com"]

        let route = subject.makeRoute(userActivity: userActivity)

        switch route {
        case .search(let url, let isPrivate, _):
            XCTAssertFalse(isPrivate)
            XCTAssertEqual(url?.absoluteString, "https://www.example.com")
        default:
            XCTFail("route was not of expected type")
        }
    }

    // Test the Route initializer with an unsupported user activity.
    func testUnsupportedUserActivity() {
        let subject = createSubject()
        let userActivity = NSUserActivity(activityType: "unsupported.activity.type")

        let route = subject.makeRoute(userActivity: userActivity)

        XCTAssertNil(route)
    }

    // MARK: - Helper

    func createSubject() -> RouteBuilder {
        let subject = RouteBuilder()
        subject.configure(isPrivate: false, prefs: makeProfile().prefs)
        trackForMemoryLeaks(subject)
        return subject
    }
}

@MainActor
final class UserActivityHandlerTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        await DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testDidChangeURL_advertisesWebBrowsingHandoff() {
        let handler = UserActivityHandler()
        trackForMemoryLeaks(handler)
        let tab = makeTab()
        let url = URL(string: "https://www.example.com/page")!

        TabEvent.post(.didChangeURL(url), for: tab)

        XCTAssertEqual(tab.userActivity?.activityType, NSUserActivityTypeBrowsingWeb)
        XCTAssertEqual(tab.userActivity?.webpageURL, url)
        XCTAssertTrue(tab.userActivity?.isEligibleForHandoff == true)
    }

    func testDidChangeURL_privateTabClearsActivity() {
        let handler = UserActivityHandler()
        trackForMemoryLeaks(handler)
        let tab = makeTab(isPrivate: true)
        tab.userActivity = NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)

        TabEvent.post(.didChangeURL(URL(string: "https://www.example.com")!), for: tab)

        XCTAssertNil(tab.userActivity)
    }

    func testDidChangeURL_internalURLClearsActivity() {
        let handler = UserActivityHandler()
        trackForMemoryLeaks(handler)
        let tab = makeTab()
        TabEvent.post(.didChangeURL(URL(string: "https://www.example.com")!), for: tab)

        TabEvent.post(.didChangeURL(URL(string: "internal://local")!), for: tab)

        XCTAssertNil(tab.userActivity)
    }

    func testDidClose_clearsActivity() {
        let handler = UserActivityHandler()
        trackForMemoryLeaks(handler)
        let tab = makeTab()
        TabEvent.post(.didChangeURL(URL(string: "https://www.example.com")!), for: tab)

        TabEvent.post(.didClose, for: tab)

        XCTAssertNil(tab.userActivity)
    }

    private func makeTab(isPrivate: Bool = false) -> Tab {
        return Tab(profile: makeProfile(), isPrivate: isPrivate, windowUUID: .XCTestDefaultUUID)
    }
}
