// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import Shared
import struct SwiftUI.AnyView
import class SwiftUI.UIHostingController
import UIKit
import XCTest

@testable import Client

@MainActor
final class TabGroupsTrayIntegrationTests: XCTestCase {
    private var tabManager: MockTabManager!
    private var groupManager: TabGroupManager!
    private var recorder: MockStoreForMiddleware<AppState>!

    override func setUp() async throws {
        try await super.setUp()
        let manager = MockTabManager()
        tabManager = manager
        DependencyHelperMock().bootstrapDependencies(injectedTabManager: manager)
        let groups = TabGroupManager()
        groups.load([])
        groupManager = groups
        manager.tabGroupManager = groups
        recorder = MockStoreForMiddleware(state: AppState())
        StoreTestUtilityHelper.setupStore(with: recorder)
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { TabGroupsFeature($0) }
        StoreTestUtilityHelper.resetStore()
        recorder = nil
        groupManager = nil
        tabManager = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testFlagDisabled_preservesExistingToolbarWithTabGroupsAvailable() {
        let (subject, navigation) = createSubject(featureEnabled: false)

        subject.viewWillAppear(false)

        XCTAssertFalse(navigation.isToolbarHidden)
        XCTAssertNil(subject.tabGroupsNativeToolbar)
        XCTAssertNil(subject.tabGroupsTopHost)
        XCTAssertEqual(subject.toolbarItems?.count, 3)
        XCTAssertTrue(subject.toolbarItems?.contains {
            $0.accessibilityIdentifier == AccessibilityIdentifiers.TabTray.newTabButton
        } == true)
    }

    func testFlagEnabled_usesNativeToolbarAndTabsSegment() throws {
        let (subject, navigation) = createSubject(featureEnabled: true)

        subject.viewWillAppear(false)

        let toolbar = try XCTUnwrap(subject.tabGroupsNativeToolbar)
        XCTAssertFalse(navigation.isToolbarHidden)
        XCTAssertTrue(navigation.isNavigationBarHidden)
        let panelView: UIView? = if #available(iOS 26.0, *) {
            subject.toolbarItems?.first { $0.customView is TabGroupsTrayGlassPanel }?.customView
        } else {
            subject.toolbarItems?.first { $0.customView === toolbar.panelSelector }?.customView
        }
        XCTAssertNotNil(panelView)
        XCTAssertTrue(subject.toolbarItems?.contains { $0.accessibilityIdentifier == "tabGroupsTray.addTab" } == true)
        XCTAssertEqual(toolbar.panelSelector.titleForSegment(at: 1), String.TabsTray.TabsSelectorNormalTabsTitle)
        XCTAssertEqual(toolbar.panelSelector.selectedSegmentIndex, 1)
        XCTAssertFalse(try XCTUnwrap(subject.tabGroupsTopHost).view.isHidden)
    }

    func testFlagEnabled_privatePanelKeepsPrivateSelectionAndShowsOverflowHeader() throws {
        let (subject, navigation) = createSubject(featureEnabled: true, selectedPanel: .privateTabs)

        subject.viewWillAppear(false)

        XCTAssertFalse(navigation.isToolbarHidden)
        XCTAssertEqual(subject.tabTrayState.selectedPanel, .privateTabs)
        XCTAssertEqual(try XCTUnwrap(subject.tabGroupsNativeToolbar).panelSelector.selectedSegmentIndex, 0)
        XCTAssertFalse(try XCTUnwrap(subject.tabGroupsTopHost).view.isHidden)
    }

    func testFlagEnabled_privatePanelOmitsCloseAllToolbarButtonOnPhoneAndIPad() throws {
        for layout in [TabTrayLayoutType.compact, .regular] {
            let (subject, _) = createSubject(featureEnabled: true, selectedPanel: .privateTabs)
            subject.layout = layout
            subject.updateToolbarItems()

            let items = try XCTUnwrap(subject.toolbarItems)
            XCTAssertFalse(items.contains {
                $0.accessibilityIdentifier == AccessibilityIdentifiers.TabTray.closeAllTabsButton
            })
        }
    }

    func testRequestCloseAllTabs_fromPrivatePanelDispatchesPrivateCloseAllAction() throws {
        let (subject, _) = createSubject(featureEnabled: true, selectedPanel: .privateTabs)

        subject.requestCloseAllTabs()

        let dispatched = try XCTUnwrap(recorder.dispatchedActions.last as? TabPanelViewAction)
        XCTAssertEqual(dispatched.panelType, .privateTabs)
        XCTAssertEqual(dispatched.actionType as? TabPanelViewActionType, .closeAllTabs)
    }

    func testFlagEnabled_syncPanelKeepsAccountGatedRefreshActionOnPhoneAndIPad() throws {
        let profile = makeProfile()
        DependencyHelperMock().bootstrapDependencies(injectedProfile: profile, injectedTabManager: tabManager)
        StoreTestUtilityHelper.setupStore(with: recorder)
        for (hasAccount, layout) in [(false, TabTrayLayoutType.compact), (true, .compact), (true, .regular)] {
            profile.hasSyncableAccountMock = hasAccount
            let (subject, _) = createSubject(featureEnabled: true, selectedPanel: .syncedTabs)
            subject.layout = layout
            subject.updateToolbarItems()
            let button = subject.toolbarItems?.first {
                $0.accessibilityIdentifier == AccessibilityIdentifiers.TabTray.syncTabsButton
            }
            XCTAssertEqual(button != nil, hasAccount)
            if hasAccount {
                let button = try XCTUnwrap(button)
                let action = try XCTUnwrap(button.action)
                recorder.dispatchedActions.removeAll()

                UIApplication.shared.sendAction(action, to: button.target, from: button, for: nil)

                let dispatched = try XCTUnwrap(recorder.dispatchedActions.last as? RemoteTabsPanelAction)
                XCTAssertEqual(dispatched.actionType as? RemoteTabsPanelActionType, .refreshTabs)
            }
        }
    }

    func testPickingADestination_asksToShowThatGroup() throws {
        let group = TabGroupID()
        let (subject, _) = createSubject(featureEnabled: true)

        subject.selectTabGroup(group)
        subject.selectTabGroup(nil)

        XCTAssertEqual(groupRequests(), [.selectTabGroup(group), .selectTabGroup(nil)])
    }

    func testMovingSelectedTabs_asksToMoveThemInTabOrderAndEndsSelection() throws {
        let tabs = makeNormalTabs(count: 3)
        let destination = TabGroupID()
        let (subject, _) = createSubject(featureEnabled: true)
        let display = try selectTabs([tabs[2], tabs[0]], of: tabs, in: subject)

        subject.moveSelectedTabs(to: destination)

        XCTAssertEqual(groupRequests(), [.moveSelectedTabs([tabs[0].tabUUID, tabs[2].tabUUID], toGroup: destination)])
        XCTAssertFalse(display.isSelectingTabs)
    }

    func testMovingSelectedTabs_toTheShownGroupDoesNothing() throws {
        let tabs = makeNormalTabs(count: 2)
        let group = TabGroup(title: "Work")
        let (subject, _) = createSubject(featureEnabled: true)
        let display = try normalDisplayView(in: subject)
        display.newState(state: panelState(tabs: tabs, groups: [group], selectedGroupID: group.id))
        tabs.forEach { $0.groupID = group.id }
        display.newState(state: panelState(tabs: tabs, groups: [group], selectedGroupID: group.id))
        subject.handleTabGroupsMenuAction(.selectTabs)
        display.toggleTabSelection(tabs[0].tabUUID)

        subject.moveSelectedTabs(to: group.id)

        XCTAssertTrue(groupRequests().isEmpty)
        XCTAssertTrue(display.isSelectingTabs)
    }

    func testClosingSelectedTabs_asksToCloseThemAndEndsSelection() throws {
        let tabs = makeNormalTabs(count: 2)
        let (subject, _) = createSubject(featureEnabled: true)
        let display = try selectTabs([tabs[1]], of: tabs, in: subject)

        subject.handleTabGroupsTrayUIAction(.closeSelectedTabs)

        XCTAssertEqual(groupRequests(), [.closeTabs([tabs[1].tabUUID])])
        XCTAssertFalse(display.isSelectingTabs)
    }

    func testSharingGroupUsesPublicURLsOfTheShownTabsOnly() throws {
        let articleURL = URL(string: "https://example.com/article")!
        let urls = [URL(string: "internal://local/about/home")!,
                    try XCTUnwrap(articleURL.encodeReaderModeURL(ReaderModeSchemeHandler.baseURL)),
                    URL(string: "https://user:password@example.com/private")!,
                    URL(string: "https://example.org/other-group")!]
        let tabs = makeNormalTabs(count: urls.count)
        zip(tabs, urls).forEach { $0.url = $1 }
        let otherGroup = TabGroup(title: "Other")
        tabs[3].groupID = otherGroup.id
        let (subject, _) = createSubject(featureEnabled: true)

        try normalDisplayView(in: subject).newState(state: panelState(tabs: tabs, groups: [otherGroup]))

        XCTAssertEqual(subject.tabGroupShareURLs, [articleURL, URL(string: "https://example.com/private")!])
    }

    func testDeletingTheShownGroup_rebuildsTheGridAndRedrawsTheToolbarBadge() throws {
        let profile: Profile = AppContainer.shared.resolve()
        let windows = WindowManagerImplementation()
        let manager = TabManagerImplementation(profile: profile,
                                               imageStore: MockDiskImageStore(),
                                               uuid: ReservedWindowUUID(uuid: .XCTestDefaultUUID, isNew: false),
                                               tabDataStore: MockTabDataStore(),
                                               tabGroupManager: groupManager,
                                               isTabGroupsEnabled: true,
                                               tabSessionStore: MockTabSessionStore(),
                                               windowManager: windows)
        DependencyHelperMock().bootstrapDependencies(injectedProfile: profile,
                                                     injectedWindowManager: windows,
                                                     injectedTabManager: manager)
        StoreTestUtilityHelper.setupStore(with: recorder)
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: manager), uuid: manager.windowUUID)
        defer { windows.windowWillClose(uuid: manager.windowUUID) }
        trackForMemoryLeaks(manager)
        let survivor = manager.addTab(zombie: true)
        let group = try groupManager.createGroup(title: "Audit")
        let removed = manager.addTab(zombie: true, groupID: group)
        let (subject, _) = createSubject(featureEnabled: true)
        let display = try normalDisplayView(in: subject)
        let middleware = TabManagerMiddleware(profile: profile, windowManager: windows)
        subject.selectTabGroup(group)
        try applyLastGroupRequest(with: middleware, to: display)
        XCTAssertEqual(display.tabsState.tabs.map(\.tabUUID), [removed.tabUUID])
        let button = ToolbarActionConfiguration(actionType: .tabs,
                                                iconName: "tabCount",
                                                numberOfTabs: 1,
                                                isEnabled: true,
                                                a11yLabel: "Tabs",
                                                a11yId: "tabs")
        XCTAssertNotNil(TabGroupsToolbarButtonViewModel.configure(button, for: manager.windowUUID).bottomLeadingBadgeImage)

        subject.performGroupOperation(group, kind: .delete)
        try applyLastGroupRequest(with: middleware, to: display)

        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [survivor.tabUUID])
        XCTAssertEqual(display.tabsState.tabs.map(\.tabUUID), [survivor.tabUUID])
        XCTAssertTrue(recorder.dispatchedModernActions.contains {
            guard case .tabGroupAppearanceChanged = $0 as? ToolbarModernAction else { return false }
            return true
        })
        XCTAssertNil(TabGroupsToolbarButtonViewModel.configure(button, for: manager.windowUUID).bottomLeadingBadgeImage)
    }

    func testFlagEnabled_syncPanelKeepsSyncSelectionAndHidesGroupsTitle() throws {
        let (subject, navigation) = createSubject(featureEnabled: true, selectedPanel: .syncedTabs)

        subject.viewWillAppear(false)

        XCTAssertFalse(navigation.isToolbarHidden)
        XCTAssertEqual(subject.tabTrayState.selectedPanel, .syncedTabs)
        XCTAssertEqual(try XCTUnwrap(subject.tabGroupsNativeToolbar).panelSelector.selectedSegmentIndex, 2)
        XCTAssertTrue(try XCTUnwrap(subject.tabGroupsTopHost).view.isHidden)
    }

    func testFlagEnabled_novaUsesPlainBarButtonForAddButton() throws {
        let theme = NovaLightTheme()
        let (subject, navigation) = createSubject(featureEnabled: true, theme: theme)

        subject.viewWillAppear(false)

        let toolbar = try XCTUnwrap(subject.tabGroupsNativeToolbar)
        let addButton = try XCTUnwrap(toolbar.items.first {
            $0.accessibilityIdentifier == "tabGroupsTray.addTab"
        })
        XCTAssertFalse(navigation.isToolbarHidden)
        XCTAssertEqual(subject.toolbarItems?.count, 5)
        XCTAssertNil(addButton.customView)
        XCTAssertEqual(addButton.tintColor, theme.colors.textPrimary)
        XCTAssertEqual(addButton.accessibilityLabel, String.TabGroups.Accessibility.NewTabButton)
    }

    func testFlagEnabled_panelSelectorFillsTheToolbarWidth() throws {
        let (subject, _) = createSubject(featureEnabled: true)
        subject.viewWillAppear(false)
        subject.view.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        subject.viewDidLayoutSubviews()

        let toolbar = try XCTUnwrap(subject.tabGroupsNativeToolbar)
        let reservedWidth = 2 * (TabGroupsTrayBarMetrics.glassButtonSize + 2 * TabGroupsTrayBarMetrics.bottomBarInset)
        XCTAssertEqual(toolbar.panelSelector.preferredWidth, 393 - reservedWidth)
    }

    func testDismissedTray_releasesWhileSelectionCallbacksRemainAlive() throws {
        weak var releasedSubject: TabTrayViewController?
        var source: TabDisplayView?
        autoreleasepool {
            let (subject, navigation) = createSubject(featureEnabled: true)
            releasedSubject = subject
            source = subject.childPanelControllers.compactMap {
                ($0.topViewController as? TabDisplayPanelViewController)?.tabDisplayView
            }.first
            subject.unsubscribeFromRedux()
            navigation.setViewControllers([], animated: false)
        }

        XCTAssertNotNil(source?.onSelectionChange)
        XCTAssertNil(releasedSubject)
        source?.onSelectionChange?()
    }

    func testGroupMenu_selectTabsStartsSelectionAndFinishSelectionEndsIt() throws {
        let (subject, _) = createSubject(featureEnabled: true)
        let display = try normalDisplayView(in: subject)

        subject.handleTabGroupsMenuAction(.selectTabs)
        XCTAssertTrue(display.isSelectingTabs)

        subject.handleTabGroupsBarAction(.finishSelection)
        XCTAssertFalse(display.isSelectingTabs)
    }

    func testGroupMenu_closeTabsAsksToCloseTheShownGroupsTabs() throws {
        let tabs = makeNormalTabs(count: 3)
        let group = TabGroup(title: "Work")
        tabs[0].groupID = group.id
        tabs[2].groupID = group.id
        let (subject, _) = createSubject(featureEnabled: true)
        try normalDisplayView(in: subject).newState(state: panelState(tabs: tabs, groups: [group], selectedGroupID: group.id))

        subject.handleTabGroupsMenuAction(.closeTabs)

        XCTAssertEqual(groupRequests(), [.closeTabs([tabs[0].tabUUID, tabs[2].tabUUID])])
    }

    func testGroupMenu_closeTabsOlderThanAsksToCloseTheShownTabsLastUsedBeforeTheCutoff() throws {
        let tabs = makeNormalTabs(count: 2)
        let (subject, _) = createSubject(featureEnabled: true)
        try normalDisplayView(in: subject).newState(state: panelState(tabs: tabs))
        let before = TabGroupsTabAge.oneDay.dateCutoff(relativeTo: Date())

        subject.handleTabGroupsMenuAction(.closeTabsOlderThan(.oneDay))

        let request = try XCTUnwrap(groupRequests().first)
        guard case let .closeTabs(tabIDs, cutoff) = request else { return XCTFail("Unexpected \(request)") }
        let after = TabGroupsTabAge.oneDay.dateCutoff(relativeTo: Date())
        XCTAssertEqual(tabIDs, tabs.map(\.tabUUID))
        XCTAssertTrue((before...after).contains(try XCTUnwrap(cutoff)))
    }

    func testSwitchingPanels_keepsTheHeaderAndShowsOnlyTheSelectedPanel() throws {
        let (subject, _) = createSubject(featureEnabled: true)
        let header = try XCTUnwrap(subject.tabGroupsTopHost)

        for panel in [TabTrayPanelType.privateTabs, .tabs, .privateTabs] {
            subject.setupOpenPanel(panelType: panel)

            XCTAssertTrue(subject.children.contains(header))
            let shownPanels = subject.children.filter { child in subject.childPanelControllers.contains { $0 === child } }
            XCTAssertEqual(shownPanels.count, 1)
            XCTAssertTrue(shownPanels.first === subject.currentPanel)
        }
    }

    func testGroupMenu_ungroupAndDeleteAskTheCoordinatorToConfirmWithTheShownGroup() throws {
        let tabs = makeNormalTabs(count: 2)
        let group = TabGroup(title: "Work")
        tabs[0].groupID = group.id
        let (subject, _) = createSubject(featureEnabled: true)
        let navigationHandler = MockTabTrayNavigationHandler()
        subject.navigationHandler = navigationHandler
        try normalDisplayView(in: subject).newState(state: panelState(tabs: tabs, groups: [group], selectedGroupID: group.id))

        subject.handleTabGroupsMenuAction(.ungroup)
        subject.handleTabGroupsMenuAction(.deleteGroup)

        let expected = [TabGroupsConfirmationViewModel(groupName: "Work", tabCount: 1, kind: .ungroup),
                        TabGroupsConfirmationViewModel(groupName: "Work", tabCount: 1, kind: .delete)]
        XCTAssertEqual(navigationHandler.confirmations.map(\.model.title), expected.map(\.title))
        XCTAssertEqual(navigationHandler.confirmations.map(\.model.message), expected.map(\.message))
        XCTAssertTrue(groupRequests().isEmpty)
        navigationHandler.confirmations.forEach { $0.onConfirm() }
        XCTAssertEqual(groupRequests(), [.ungroupTabGroup(group.id), .deleteTabGroup(group.id)])
    }

    func testConfirmedGroupOperations_askToUngroupOrDelete() {
        let group = TabGroupID()
        let (subject, _) = createSubject(featureEnabled: true)

        subject.performGroupOperation(group, kind: .ungroup)
        subject.performGroupOperation(group, kind: .delete)

        XCTAssertEqual(groupRequests(), [.ungroupTabGroup(group), .deleteTabGroup(group)])
    }

    func testSelectionBar_showSelectionsAsksTheCoordinatorToShowOnlyTheSelectedTabs() throws {
        let tabs = makeNormalTabs(count: 2)
        let (subject, _) = createSubject(featureEnabled: true)
        let navigationHandler = MockTabTrayNavigationHandler()
        subject.navigationHandler = navigationHandler
        let display = try selectTabs([tabs[0]], of: tabs, in: subject)

        subject.handleTabGroupsBarAction(.showSelections)

        XCTAssertEqual(navigationHandler.shownSelectedTabs.count, 1)
        XCTAssertTrue(subject.tabGroupsSelectionHost === navigationHandler.shownSelectedTabs.first)
        let selectionView = try XCTUnwrap(subject.tabGroupsSelectionDisplayView)
        XCTAssertTrue(selectionView.showsOnlySelectedTabs)
        XCTAssertEqual(selectionView.selectionProvider?(), display.selectedTabIDs)
    }

    func testSelectionBar_createGroupFromSelectionOpensTheEditorAndCreatesTheGroupOnSave() throws {
        let tabs = makeNormalTabs(count: 2)
        let (subject, _) = createSubject(featureEnabled: true)
        let navigationHandler = MockTabTrayNavigationHandler()
        subject.navigationHandler = navigationHandler
        _ = try selectTabs([tabs[1]], of: tabs, in: subject)

        subject.handleTabGroupsBarAction(.createGroupFromSelection)
        navigationHandler.editors.first?.onSave("Work", TabGroup.defaultIcon, TabGroupColorPalette.defaultColor)

        XCTAssertEqual(navigationHandler.editors.count, 1)
        XCTAssertNil(navigationHandler.editors.first?.group)
        XCTAssertEqual(groupRequests(), [.createTabGroup(name: "Work",
                                                         icon: TabGroup.defaultIcon,
                                                         color: TabGroupColorPalette.defaultColor,
                                                         tabIDs: [tabs[1].tabUUID])])
    }

    private func normalDisplayView(in subject: TabTrayViewController) throws -> TabDisplayView {
        try XCTUnwrap(subject.childPanelControllers.compactMap {
            $0.topViewController as? TabDisplayPanelViewController
        }.first { $0.panelType == .tabs }?.tabDisplayView)
    }

    private func makeNormalTabs(count: Int) -> [Tab] {
        let tabs = (0..<count).map { _ in MockTab(profile: makeProfile(), windowUUID: tabManager.windowUUID) }
        tabManager.normalTabs = tabs
        tabs.forEach { tabManager.tabsByUUID[$0.tabUUID] = $0 }
        return tabs
    }

    /// The normal tabs panel's state for `tabs`, as `TabManagerMiddleware` reports it.
    private func panelState(tabs: [Tab], groups: [TabGroup] = [], selectedGroupID: TabGroupID? = nil) -> TabsPanelState {
        let models = tabs.map {
            TabModel(tabUUID: $0.tabUUID,
                     isSelected: false,
                     isPrivate: false,
                     isFxHomeTab: false,
                     tabTitle: "Example",
                     url: $0.url,
                     screenshot: nil,
                     hasHomeScreenshot: false,
                     hasScreenshotOnDisk: false,
                     groupID: $0.groupID)
        }
        return TabsPanelState(windowUUID: .XCTestDefaultUUID)
            .copy(tabs: models)
            .copy(tabGroups: groups)
            .copy(selectedTabGroupID: selectedGroupID)
    }

    private func selectTabs(_ selected: [Tab], of tabs: [Tab], in subject: TabTrayViewController) throws -> TabDisplayView {
        let display = try normalDisplayView(in: subject)
        display.newState(state: panelState(tabs: tabs))
        subject.handleTabGroupsMenuAction(.selectTabs)
        selected.forEach { display.toggleTabSelection($0.tabUUID) }
        subject.view.layoutIfNeeded()
        return display
    }

    private func groupRequests() -> [TabGroupsAction] {
        recorder.dispatchedModernActions.compactMap { $0 as? TabGroupsAction }
    }

    /// Runs the tray's last tab group request through the middleware and the reducer, as the store would.
    private func applyLastGroupRequest(with middleware: TabManagerMiddleware, to display: TabDisplayView) throws {
        let request = try XCTUnwrap(groupRequests().last)
        let state = AppState(presentedComponents: PresentedComponentsState(components: [.tabsPanel(display.sourceState)]))
        recorder.dispatchedActions.removeAll()
        middleware.modernProvider(state, request, .XCTestDefaultUUID)
        let refresh = try XCTUnwrap(recorder.dispatchedActions.last as? TabPanelMiddlewareAction)
        display.newState(state: TabsPanelState.legacyReducer(display.sourceState, refresh))
    }

    private func createSubject(featureEnabled: Bool,
                               selectedPanel: TabTrayPanelType = .tabs,
                               theme: Theme = LightTheme(),
                               file: StaticString = #filePath,
                               line: UInt = #line) -> (TabTrayViewController, UINavigationController) {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: featureEnabled) }
        var utils = MockTabTrayUtils()
        utils.displaysExperimentUI = false
        let subject = TabTrayViewController(panelType: selectedPanel,
                                            tabTrayUtils: utils,
                                            themeManager: MockThemeManager(currentTheme: theme),
                                            windowUUID: .XCTestDefaultUUID)
        subject.layout = .compact
        subject.usesTabGroups = true
        subject.childPanelControllers = makeChildPanels()
        subject.setupOpenPanel(panelType: selectedPanel)
        subject.setupTabGroupsUI()
        let navigation = DismissableNavigationViewController(rootViewController: subject)
        trackForMemoryLeaks(subject, file: file, line: line)
        return (subject, navigation)
    }

    private func makeChildPanels() -> [UINavigationController] {
        let delegate = MockTabDisplayViewDragAndDropInteraction()
        let normal = TabDisplayPanelViewController(isPrivateMode: false,
                                                   windowUUID: .XCTestDefaultUUID,
                                                   dragAndDropDelegate: delegate)
        let privateTabs = TabDisplayPanelViewController(isPrivateMode: true,
                                                        windowUUID: .XCTestDefaultUUID,
                                                        dragAndDropDelegate: delegate)
        let sync = RemoteTabsPanel(windowUUID: .XCTestDefaultUUID)
        return [normal, privateTabs, sync].map {
            ThemedNavigationController(rootViewController: $0, windowUUID: .XCTestDefaultUUID)
        }
    }
}

@MainActor
private final class MockTabTrayNavigationHandler: TabTrayNavigationHandler {
    var editors: [(group: TabGroup?, onSave: (String, TabGroupIcon, CodableColor) -> Void)] = []
    var shownSelectedTabs: [UIHostingController<AnyView>] = []
    var confirmations: [(model: TabGroupsConfirmationViewModel, onConfirm: @MainActor () -> Void)] = []

    func start(panelType: TabTrayPanelType, navigationController: UINavigationController) {}

    func showTabGroupEditor(group: TabGroup?, onSave: @escaping (String, TabGroupIcon, CodableColor) -> Void) {
        editors.append((group, onSave))
    }

    func showSelectedTabs(_ content: AnyView) -> UIHostingController<AnyView> {
        let host = UIHostingController(rootView: content)
        shownSelectedTabs.append(host)
        return host
    }

    func shareTabGroup(urls: [URL], sourceView: UIView) {}

    func showTabGroupConfirmation(_ model: TabGroupsConfirmationViewModel, onConfirm: @escaping @MainActor () -> Void) {
        confirmations.append((model, onConfirm))
    }

    func dismissSelectedTabs() {}
}
