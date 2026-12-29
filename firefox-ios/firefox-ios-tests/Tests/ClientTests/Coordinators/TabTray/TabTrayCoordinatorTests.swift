// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean
import SwiftUI
import XCTest
@testable import Client

@MainActor
final class TabTrayCoordinatorTests: XCTestCase {
    private var mockRouter: MockRouter!
    private var profile: MockProfile!
    private var parentCoordinator: MockTabTrayCoordinatorDelegate!
    private var tabManager: TabManager!

    override func setUp() async throws {
        try await super.setUp()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let mockTabManager = MockTabManager()
        DependencyHelperMock().bootstrapDependencies(injectedTabManager: mockTabManager)
        mockRouter = MockRouter(navigationController: MockNavigationController())
        profile = makeProfile()
        parentCoordinator = MockTabTrayCoordinatorDelegate()
        tabManager = mockTabManager
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in
            TabGroupsFeature(variables)
        }
        mockRouter = nil
        profile = nil
        parentCoordinator = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testInitialState() {
        let subject = createSubject()

        XCTAssertTrue(subject.childCoordinators.isEmpty)
        XCTAssertEqual(mockRouter.setRootViewControllerCalled, 1)
    }

    func testTabGroupsUIIsReadyWhenViewLoadsDuringInitialization() throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        let manager = try XCTUnwrap(tabManager as? MockTabManager)
        manager.tabGroupManager = MockTabGroupManager()

        let subject = createSubject()

        XCTAssertEqual(subject.tabTrayViewController?.usesTabGroups, true)
        XCTAssertNotNil(subject.tabTrayViewController?.tabGroupsTopHost)
        XCTAssertNotNil(subject.tabTrayViewController?.tabGroupsNativeToolbar)
    }

    func testTabGroupsUIIsAbsentWithoutFlagOrGroupManager() throws {
        let manager = try XCTUnwrap(tabManager as? MockTabManager)
        manager.tabGroupManager = nil
        for isEnabled in [false, true] {
            FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: isEnabled) }

            let subject = createSubject()

            XCTAssertEqual(subject.tabTrayViewController?.usesTabGroups, false)
            XCTAssertNil(subject.tabTrayViewController?.tabGroupsTopHost)
            XCTAssertNil(subject.tabTrayViewController?.tabGroupsNativeToolbar)
        }
    }

    func testStart_RegularTabsPanel() {
        let subject = createSubject()
        subject.start(panelType: .tabs, navigationController: UINavigationController())

        XCTAssertFalse(subject.childCoordinators.isEmpty)
        XCTAssertEqual(mockRouter.setRootViewControllerCalled, 1)
    }

    func testStart_PrivateTabsPanel() {
        let subject = createSubject()
        subject.start(panelType: .privateTabs, navigationController: UINavigationController())

        XCTAssertFalse(subject.childCoordinators.isEmpty)
        XCTAssertEqual(mockRouter.setRootViewControllerCalled, 1)
    }

    func testStart_RemoteTabsPanel() {
        let subject = createSubject()
        subject.start(panelType: .syncedTabs, navigationController: UINavigationController())

        XCTAssertFalse(subject.childCoordinators.isEmpty)
        XCTAssertEqual(mockRouter.setRootViewControllerCalled, 1)
    }

    func testStart_reselectingSamePanel_reusesTabsCoordinator() {
        let subject = createSubject()
        let navigationController = UINavigationController()

        subject.start(panelType: .tabs, navigationController: navigationController)
        subject.start(panelType: .tabs, navigationController: navigationController)
        subject.start(panelType: .tabs, navigationController: navigationController)

        XCTAssertEqual(subject.childCoordinators.count, 1)
    }

    func testStart_switchingBetweenPanels_createsOneCoordinatorPerPanel() {
        let subject = createSubject()
        let regularNavigationController = UINavigationController()
        let privateNavigationController = UINavigationController()

        for _ in 0..<3 {
            subject.start(panelType: .tabs, navigationController: regularNavigationController)
            subject.start(panelType: .privateTabs, navigationController: privateNavigationController)
        }

        XCTAssertEqual(subject.childCoordinators.count, 2)
    }

    func testDidFinishCalled() {
        let subject = createSubject()
        subject.start(panelType: .tabs, navigationController: UINavigationController())
        subject.didFinish()

        XCTAssertEqual(parentCoordinator.didDismissWasCalled, 1)
    }

    // MARK: - Preloading before presentation
    func testStartWith_withExperiment_loadsTrayAndSelectedTabsPanel() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let subject = createSubject()

        subject.start(with: .tabs)

        let tray = try XCTUnwrap(subject.tabTrayViewController)
        let panel = try XCTUnwrap(tray.currentExperimentPanel)
        let tabsPanel = try XCTUnwrap(panel.topViewController as? TabDisplayPanelViewController)
        XCTAssertTrue(tray.isViewLoaded)
        XCTAssertTrue(panel.isViewLoaded)
        XCTAssertTrue(tabsPanel.isViewLoaded)
    }

    func testStartWith_withoutExperiment_loadsTrayAndSelectedTabsPanel() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        let subject = createSubject(panelType: .privateTabs)

        subject.start(with: .privateTabs)

        let tray = try XCTUnwrap(subject.tabTrayViewController)
        let panel = try XCTUnwrap(tray.currentPanel)
        let tabsPanel = try XCTUnwrap(panel.topViewController as? TabDisplayPanelViewController)
        XCTAssertTrue(tray.isViewLoaded)
        XCTAssertTrue(tabsPanel.isViewLoaded)
    }

    func testStartWith_syncedTabs_doesNotPreloadRemoteTabsPanel() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let subject = createSubject(panelType: .syncedTabs)

        subject.start(with: .syncedTabs)

        let tray = try XCTUnwrap(subject.tabTrayViewController)
        let panel = try XCTUnwrap(tray.currentExperimentPanel)
        let remotePanel = try XCTUnwrap(panel.topViewController as? RemoteTabsPanel)
        XCTAssertTrue(tray.isViewLoaded)
        XCTAssertFalse(remotePanel.isViewLoaded)
    }

    // MARK: - Tab Groups
    func testShowTabGroupEditor_closesTheEditorAfterSavingOrCancelling() throws {
        let gleanWrapper = MockGleanWrapper()
        let subject = createSubject(gleanWrapper: gleanWrapper)
        var saved: [String] = []

        subject.showTabGroupEditor(group: TabGroup(title: "Work")) { name, _, _ in saved.append(name) }
        let editHost = try XCTUnwrap(mockRouter.presentedViewController as? UIHostingController<TabGroupEditorView>)
        XCTAssertTrue(editHost.rootView.isEditing)
        editHost.rootView.onSave("Home", TabGroup.defaultIcon, TabGroupColorPalette.defaultColor)
        subject.showTabGroupEditor(group: nil) { name, _, _ in saved.append(name) }
        let createHost = try XCTUnwrap(mockRouter.presentedViewController as? UIHostingController<TabGroupEditorView>)
        XCTAssertFalse(createHost.rootView.isEditing)
        createHost.rootView.onCancel()

        XCTAssertEqual(gleanWrapper.savedEvents.count, 3)
        XCTAssertTrue(gleanWrapper.savedEvents.last as AnyObject === GleanMetrics.TabGroups.creationFlowCancelled)
        XCTAssertEqual(saved, ["Home"])
        XCTAssertEqual(mockRouter.dismissCalled, 2)
    }

    func testShowTabGroupEditor_swipingDownCancelsTheEdit() throws {
        let gleanWrapper = MockGleanWrapper()
        let subject = createSubject(gleanWrapper: gleanWrapper)

        subject.showTabGroupEditor(group: TabGroup(title: "Work")) { _, _, _ in XCTFail("Unexpected save") }
        let dismiss = try XCTUnwrap(mockRouter.savedCompletion)
        dismiss()

        XCTAssertEqual(gleanWrapper.savedEvents.count, 2)
        XCTAssertTrue(gleanWrapper.savedEvents.last as AnyObject === GleanMetrics.TabGroups.editFlowCancelled)
    }

    func testShowSelectedTabs_presentsTheSheetAndDismissSelectedTabsClosesIt() {
        let subject = createSubject()

        let host = subject.showSelectedTabs(AnyView(EmptyView()))
        subject.dismissSelectedTabs()

        XCTAssertTrue(mockRouter.presentedViewController === host)
        XCTAssertEqual(host.sheetPresentationController?.detents.count, 1)
        XCTAssertEqual(mockRouter.dismissCalled, 1)
    }

    func testShareTabGroup_presentsTheShareSheetFromTheSourceView() throws {
        let gleanWrapper = MockGleanWrapper()
        let subject = createSubject(gleanWrapper: gleanWrapper)
        let sourceView = UIView()

        subject.shareTabGroup(urls: [URL(string: "https://example.com")!], sourceView: sourceView)

        let activity = try XCTUnwrap(mockRouter.presentedViewController as? UIActivityViewController)
        XCTAssertTrue(activity.popoverPresentationController?.sourceView === sourceView)
        let completion = try XCTUnwrap(activity.completionWithItemsHandler)
        completion(nil, false, nil, nil)
        XCTAssertTrue(gleanWrapper.savedEvents.isEmpty)
        completion(.copyToPasteboard, true, nil, nil)
        XCTAssertEqual(gleanWrapper.savedEvents.count, 1)
        XCTAssertTrue(gleanWrapper.savedEvents.first as AnyObject === GleanMetrics.TabGroups.shared)
    }

    func testShowTabGroupConfirmation_presentsTheConfirmationAlert() throws {
        let gleanWrapper = MockGleanWrapper()
        let subject = createSubject(gleanWrapper: gleanWrapper)
        let model = TabGroupsConfirmationViewModel(groupName: "Work", tabCount: 2, kind: .delete)

        subject.showTabGroupConfirmation(model) {}

        let navigationController = try XCTUnwrap(mockRouter.navigationController as? MockNavigationController)
        let alert = try XCTUnwrap(navigationController.presentedViewController as? UIAlertController)
        XCTAssertEqual(mockRouter.presentCalled, 0)
        XCTAssertEqual(gleanWrapper.savedEvents.count, 1)
        XCTAssertTrue(gleanWrapper.savedEvents.first as AnyObject === GleanMetrics.TabGroups.deletionFlowStarted)
        XCTAssertEqual(alert.title, model.title)
        XCTAssertEqual(alert.message, model.message)
        XCTAssertEqual(alert.actions.map(\.title), [model.cancelTitle, model.actionTitle])
    }

    func testShowTabGroupConfirmation_ungroupDoesNotStartDeletion() {
        let gleanWrapper = MockGleanWrapper()
        let subject = createSubject(gleanWrapper: gleanWrapper)
        let model = TabGroupsConfirmationViewModel(groupName: "Work", tabCount: 2, kind: .ungroup)

        subject.showTabGroupConfirmation(model) {}

        XCTAssertTrue(gleanWrapper.savedEvents.isEmpty)
    }

    // MARK: - Helpers
    private func createSubject(panelType: TabTrayPanelType = .tabs,
                               gleanWrapper: MockGleanWrapper = MockGleanWrapper(),
                               file: StaticString = #filePath,
                               line: UInt = #line) -> TabTrayCoordinator {
        let subject = TabTrayCoordinator(router: mockRouter,
                                         tabTraySection: panelType,
                                         profile: profile,
                                         tabManager: tabManager,
                                         tabGroupsTelemetry: TabGroupsTelemetry(gleanWrapper: gleanWrapper))
        subject.parentCoordinator = parentCoordinator

        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }

    private func setupNimbusTabTrayUIExperimentTesting(isEnabled: Bool) {
        FxNimbus.shared.features.tabTrayUiExperiments.with { _ in
            return TabTrayUiExperiments(enabled: isEnabled)
        }
    }
}
