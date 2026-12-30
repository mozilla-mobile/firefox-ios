// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import XCTest

@testable import Client

@MainActor
final class UIViewControllerExtensionTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies(injectedProfile: makeProfile())
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testPresentThemedViewController_whenViewIsNotInWindow_presentsWithPresenterWindowUUID() {
        let subject = MockWindowAwarePresenter(windowUUID: .XCTestDefaultUUID)
        let viewController = UIViewController()
        XCTAssertNil(subject.view.window)

        subject.presentThemedViewController(navItemLocation: .Left,
                                            navItemText: .Close,
                                            vcBeingPresented: viewController,
                                            topTabsVisible: false)

        let navigationController = subject.lastPresented as? ThemedNavigationController
        XCTAssertEqual(navigationController?.topViewController, viewController)
        XCTAssertEqual(navigationController?.windowUUID, .XCTestDefaultUUID)
    }

    func testPresentThemedViewController_whenNoWindowUUIDIsAvailable_doesNotPresent() {
        let subject = MockPresenter()

        subject.presentThemedViewController(navItemLocation: .Left,
                                            navItemText: .Close,
                                            vcBeingPresented: UIViewController(),
                                            topTabsVisible: false)

        XCTAssertNil(subject.lastPresented)
    }
}

private class MockPresenter: UIViewController {
    var lastPresented: UIViewController?

    override func present(_ viewControllerToPresent: UIViewController,
                          animated flag: Bool,
                          completion: (() -> Void)? = nil) {
        lastPresented = viewControllerToPresent
    }
}

private final class MockWindowAwarePresenter: MockPresenter, ThemeUUIDIdentifiable {
    let windowUUID: WindowUUID
    var currentWindowUUID: WindowUUID? { windowUUID }

    init(windowUUID: WindowUUID) {
        self.windowUUID = windowUUID
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
