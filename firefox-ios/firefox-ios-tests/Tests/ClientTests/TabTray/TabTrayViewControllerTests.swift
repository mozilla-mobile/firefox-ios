// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

@testable import Client

@MainActor
final class TabTrayViewControllerTests: XCTestCase {
    var delegate: MockTabTrayViewControllerDelegate!
    var navigationController: DismissableNavigationViewController!
    private var tabManager: MockTabManager!
    let windowUUID: WindowUUID = .XCTestDefaultUUID

    override func setUp() async throws {
        try await super.setUp()
        let mockTabManager = MockTabManager()
        DependencyHelperMock().bootstrapDependencies(injectedTabManager: mockTabManager)
        delegate = MockTabTrayViewControllerDelegate()
        navigationController = DismissableNavigationViewController()
        tabManager = mockTabManager
    }

    override func tearDown() async throws {
        delegate = nil
        navigationController = nil
        DependencyHelperMock().reset()

        try await super.tearDown()
    }

    func testSwipeThemeKeepsEachPanelsAccentGradient() {
        let regularTheme = NovaLightTheme()
        let privateTheme = NovaPrivateTheme()
        let swipeTheme = TabTrayPanelSwipeTheme(from: regularTheme, to: privateTheme, progress: 0.5)
        let regularSwipeTheme = swipeTheme.withAccentGradient(from: regularTheme)
        let privateSwipeTheme = swipeTheme.withAccentGradient(from: privateTheme)

        XCTAssertEqual(regularSwipeTheme.colors.gradientAccent.colors, regularTheme.colors.gradientAccent.colors)
        XCTAssertEqual(privateSwipeTheme.colors.gradientAccent.colors, privateTheme.colors.gradientAccent.colors)
        XCTAssertEqual(regularSwipeTheme.colors.layer1, privateSwipeTheme.colors.layer1)
    }

    // MARK: Compact layout
    func testToolbarItems_ForCompact() {
        let viewController = createSubject()
        viewController.layout = .compact
        viewController.viewWillAppear(false)

        XCTAssertEqual(viewController.segmentControlItems.count, 3)
        guard let navController = viewController.navigationController else {
            XCTFail("NavigationController is expected")
            return
        }

        XCTAssertFalse(navController.isToolbarHidden)
        XCTAssertNil(viewController.navigationItem.titleView)
    }

    func testBottomToolbarItems_ForTabsInCompact() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        let viewController = createSubject()

        viewController.layout = .compact
        viewController.viewWillAppear(false)

        XCTAssertEqual(viewController.toolbarItems?.count, 3)
    }

    func testBottomToolbarItems_ForPrivateTabsInCompact() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        let viewController = createSubject(selectedSegment: .privateTabs)

        viewController.layout = .compact
        viewController.viewWillAppear(false)

        XCTAssertEqual(viewController.toolbarItems?.count, 3)
    }

    func testBottomToolbarItems_ForSyncTabsEnabledInCompact() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        let viewController = createSubject(selectedSegment: .syncedTabs)
        viewController.layout = .compact
        viewController.viewWillAppear(false)

        XCTAssertEqual(viewController.toolbarItems?.count, 0)
    }

    func testBottomToolbarItemsWithExperiment_ForTabsInCompact() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let viewController = createSubject()

        viewController.layout = .compact
        viewController.viewWillAppear(false)

        XCTAssertEqual(viewController.toolbarItems?.count, 5)
    }

    func testBottomToolbarItemsWithExperiment_ForPrivateTabsInCompact() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let viewController = createSubject(selectedSegment: .privateTabs)

        viewController.layout = .compact
        viewController.viewWillAppear(false)

        XCTAssertEqual(viewController.toolbarItems?.count, 5)
    }

    func testBottomToolbarItemsWithExperiment_ForSyncTabsEnabledInCompact() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let viewController = createSubject(selectedSegment: .syncedTabs)
        viewController.layout = .compact
        viewController.viewWillAppear(false)

        XCTAssertEqual(viewController.toolbarItems?.count, 2)
    }

    // MARK: Regular layout
    func testToolbarItems_ForRegular() {
        let viewController = createSubject()
        viewController.layout = .regular
        viewController.viewWillAppear(false)

        XCTAssertEqual(viewController.segmentControlItems.count, 3)
        guard let navController = viewController.navigationController else {
            XCTFail("NavigationController is expected")
            return
        }

        XCTAssertTrue(navController.isToolbarHidden)
        XCTAssertNotNil(viewController.navigationItem.titleView)
    }

    // MARK: - Private
    private func createSubject(selectedSegment: TabTrayPanelType = .tabs,
                               file: StaticString = #filePath,
                               line: UInt = #line) -> TabTrayViewController {
        let subject = TabTrayViewController(panelType: selectedSegment, windowUUID: .XCTestDefaultUUID)
        subject.delegate = delegate
        subject.childPanelControllers = makeChildPanels()
        subject.setupOpenPanel(panelType: selectedSegment)
        let navigationController = createNavigationController(root: subject)
        navigationController.isNavigationBarHidden = false

        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }

    private func createNavigationController(root: UIViewController) -> UINavigationController {
        let navigationController = DismissableNavigationViewController(rootViewController: root)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let modalPresentationStyle: UIModalPresentationStyle = isPad ? .fullScreen: .formSheet
        navigationController.modalPresentationStyle = modalPresentationStyle

        return navigationController
    }

    private func makeChildPanels() -> [UINavigationController] {
        let delegate = MockTabDisplayViewDragAndDropInteraction()
        let regularTabsPanel = TabDisplayPanelViewController(isPrivateMode: false,
                                                             windowUUID: .XCTestDefaultUUID,
                                                             dragAndDropDelegate: delegate)
        let privateTabsPanel = TabDisplayPanelViewController(isPrivateMode: true,
                                                             windowUUID: .XCTestDefaultUUID,
                                                             dragAndDropDelegate: delegate)
        let syncTabs = RemoteTabsPanel(windowUUID: .XCTestDefaultUUID)
        return [
            ThemedNavigationController(rootViewController: regularTabsPanel, windowUUID: windowUUID),
            ThemedNavigationController(rootViewController: privateTabsPanel, windowUUID: windowUUID),
            ThemedNavigationController(rootViewController: syncTabs, windowUUID: windowUUID)
        ]
    }

    private func setupNimbusTabTrayUIExperimentTesting(isEnabled: Bool) {
        FxNimbus.shared.features.tabTrayUiExperiments.with { _ in
            return TabTrayUiExperiments(
                enabled: isEnabled
            )
        }
    }
}

// MARK: MockTabTrayViewControllerDelegate
class MockTabTrayViewControllerDelegate: TabTrayViewControllerDelegate {
    func didFinish(shouldShowOverlay: Bool) {}
}
