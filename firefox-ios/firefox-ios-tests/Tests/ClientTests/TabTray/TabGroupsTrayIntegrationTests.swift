// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import Shared
import class SwiftUI.UIHostingController
import UIKit
import XCTest

@testable import Client

@MainActor
final class TabGroupsTrayIntegrationTests: XCTestCase {
    private var tabManager: MockTabManager!
    private var groupManager: TabGroupManager!

    override func setUp() async throws {
        try await super.setUp()
        let manager = MockTabManager()
        tabManager = manager
        DependencyHelperMock().bootstrapDependencies(injectedTabManager: manager)
        let groups = TabGroupManager()
        groups.load([])
        groupManager = groups
        manager.tabGroupManager = groups
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { TabGroupsFeature($0) }
        groupManager = nil
        tabManager = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testFlagDisabled_preservesExistingToolbarWithGroupsControllerAvailable() {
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

    func testFlagEnabled_withoutGroupManager_preservesTheExistingToolbar() {
        tabManager.tabGroupManager = nil
        let (subject, navigation) = createSubject(featureEnabled: true)

        subject.viewWillAppear(false)

        XCTAssertFalse(navigation.isToolbarHidden)
        XCTAssertNil(subject.tabGroupsController)
        XCTAssertNil(subject.tabGroupsNativeToolbar)
        XCTAssertNil(subject.tabGroupsTopHost)
        XCTAssertEqual(subject.toolbarItems?.count, 3)
    }

    func testFlagEnabled_usesNativeToolbarAndTabsSegment() throws {
        let (subject, navigation) = createSubject(featureEnabled: true)

        subject.viewWillAppear(false)

        let toolbar = try XCTUnwrap(subject.tabGroupsNativeToolbar)
        XCTAssertFalse(navigation.isToolbarHidden)
        XCTAssertTrue(navigation.isNavigationBarHidden)
        XCTAssertTrue(subject.toolbarItems?.contains { $0.customView === toolbar.panelSelector } == true)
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
        let recorder = MockStoreForMiddleware(state: AppState())
        StoreTestUtilityHelper.setupStore(with: recorder)
        defer { StoreTestUtilityHelper.resetStore() }

        subject.requestCloseAllTabs()

        let dispatched = try XCTUnwrap(recorder.dispatchedActions.last as? TabPanelViewAction)
        XCTAssertEqual(dispatched.panelType, .privateTabs)
        XCTAssertEqual(dispatched.actionType as? TabPanelViewActionType, .closeAllTabs)
    }

    func testFlagEnabled_syncPanelKeepsAccountGatedRefreshActionOnPhoneAndIPad() throws {
        let profile = makeProfile()
        DependencyHelperMock().bootstrapDependencies(injectedProfile: profile, injectedTabManager: tabManager)
        let recorder = MockStoreForMiddleware(state: AppState())
        StoreTestUtilityHelper.setupStore(with: recorder)
        defer { StoreTestUtilityHelper.resetStore() }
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

    func testSelectingTrayGroupWhileBrowsingPrivatelyPreservesPrivateTabsAndBrowserSelection() async throws {
        let normal = MockTab(profile: makeProfile(), windowUUID: tabManager.windowUUID)
        let privateTab = MockTab(profile: makeProfile(), isPrivate: true, windowUUID: tabManager.windowUUID)
        tabManager.normalTabs = [normal]
        tabManager.privateTabs = [privateTab]
        tabManager.tabsByUUID[normal.tabUUID] = normal
        tabManager.selectedTab = privateTab
        let group = try groupManager.createGroup(title: "Work")
        groupManager.assign([normal], to: group)
        let (subject, _) = createSubject(featureEnabled: true)

        subject.selectTabGroup(group)

        XCTAssertEqual(subject.tabGroupsController?.state.selectedGroupID, group)
        XCTAssertTrue(tabManager.selectedTab === privateTab)
        XCTAssertEqual(tabManager.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        XCTAssertTrue(tabManager.lastSelectedTabs.isEmpty)
    }

    func testCreatingEmptyGroupWhileBrowsingPrivatelyPreservesPrivateSelection() throws {
        let (_, privateTab) = preparePrivateSelection()
        let (subject, _) = createSubject(featureEnabled: true)

        let created = subject.createTabGroup(name: "Work",
                                             icon: TabGroup.defaultIcon,
                                             color: TabGroupColorPalette.defaultColor,
                                             tabIDs: [])

        XCTAssertTrue(created)
        XCTAssertEqual(subject.tabGroupsController?.state.selectedGroupID, groupManager.groups.first?.id)
        XCTAssertEqual(tabManager.addedTabs.count, 1)
        XCTAssertTrue(tabManager.selectedTab === privateTab)
        XCTAssertEqual(tabManager.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        XCTAssertTrue(tabManager.lastSelectedTabs.isEmpty)
    }

    func testCreatingGroupFromSelectionWhileBrowsingPrivatelyPreservesPrivateSelection() throws {
        let (normalTab, privateTab) = preparePrivateSelection()
        let (subject, _) = createSubject(featureEnabled: true)

        let created = subject.createTabGroup(name: "Work",
                                             icon: TabGroup.defaultIcon,
                                             color: TabGroupColorPalette.defaultColor,
                                             tabIDs: [normalTab.tabUUID])

        XCTAssertTrue(created)
        XCTAssertEqual(subject.tabGroupsController?.state.selectedGroupID, normalTab.groupID)
        XCTAssertTrue(tabManager.selectedTab === privateTab)
        XCTAssertEqual(tabManager.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        XCTAssertTrue(tabManager.lastSelectedTabs.isEmpty)
    }

    func testMovingSelectedTabsWhileBrowsingPrivatelyPreservesPrivateSelection() throws {
        let (normalTab, privateTab) = preparePrivateSelection()
        let destination = try groupManager.createGroup(title: "Work")
        let (subject, _) = createSubject(featureEnabled: true)
        let panel = try XCTUnwrap(subject.childPanelControllers.compactMap {
            $0.topViewController as? TabDisplayPanelViewController
        }.first { $0.panelType == .tabs })
        let display = panel.tabDisplayView
        display.tabGroupsController = subject.tabGroupsController
        let model = TabModel.emptyState(tabUUID: normalTab.tabUUID, title: "Example")
        display.newState(state: display.tabsState.copy(tabs: [model]))
        display.isSelectingTabs = true
        display.toggleTabSelection(normalTab.tabUUID)

        subject.moveSelectedTabs(to: destination)

        XCTAssertEqual(normalTab.groupID, destination)
        XCTAssertEqual(subject.tabGroupsController?.state.selectedGroupID, destination)
        XCTAssertTrue(tabManager.selectedTab === privateTab)
        XCTAssertEqual(tabManager.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        XCTAssertTrue(tabManager.lastSelectedTabs.isEmpty)
    }

    func testSharingGroupUsesPublicURLsAndExcludesOtherDestinations() throws {
        let articleURL = URL(string: "https://example.com/article")!
        let urls = [URL(string: "internal://local/about/home")!,
                    try XCTUnwrap(articleURL.encodeReaderModeURL(ReaderModeSchemeHandler.baseURL)),
                    URL(string: "https://user:password@example.com/private")!,
                    URL(string: "https://example.org/other-group")!]
        let tabs = urls.map { url in
            let tab = MockTab(profile: makeProfile(), windowUUID: tabManager.windowUUID)
            tab.url = url
            return tab
        }
        tabManager.normalTabs = tabs
        let otherGroup = try groupManager.createGroup(title: "Other")
        groupManager.assign([tabs[3]], to: otherGroup)
        let (subject, _) = createSubject(featureEnabled: true)

        XCTAssertEqual(subject.tabGroupShareURLs, [articleURL, URL(string: "https://example.com/private")!])
    }

    func testCreatingGroupBeforeMetadataLoadsDoesNotAddOrSelectATab() {
        tabManager.tabGroupManager = TabGroupManager()
        let (subject, _) = createSubject(featureEnabled: true)

        let created = subject.createTabGroup(name: "Work",
                                             icon: TabGroup.defaultIcon,
                                             color: TabGroupColorPalette.defaultColor,
                                             tabIDs: [])

        XCTAssertFalse(created)
        XCTAssertFalse(tabManager.addTabWasCalled)
        XCTAssertTrue(tabManager.addedTabs.isEmpty)
        XCTAssertTrue(tabManager.lastSelectedTabs.isEmpty)
    }

    func testCreatingEmptyGroupAddsATabWithItsNewMembership() throws {
        let (subject, _) = createSubject(featureEnabled: true)

        let created = subject.createTabGroup(name: "Work",
                                             icon: TabGroup.defaultIcon,
                                             color: TabGroupColorPalette.defaultColor,
                                             tabIDs: [])

        XCTAssertTrue(created)
        let group = try XCTUnwrap(groupManager.groups.first)
        let tab = try XCTUnwrap(tabManager.addedTabs.first)
        XCTAssertEqual(tab.groupID, group.id)
        XCTAssertTrue(tabManager.selectedTab === tab)
    }

    func testGroupChangesRedrawToolbarWithSelectedBrowsingModeCount() throws {
        let recorder = MockStoreForMiddleware(state: AppState())
        StoreTestUtilityHelper.setupStore(with: recorder)
        defer { StoreTestUtilityHelper.resetStore() }
        let profile = makeProfile()
        let normalTabs = (0..<3).map { _ in Tab(profile: profile, windowUUID: .XCTestDefaultUUID) }
        let privateTab = Tab(profile: profile, isPrivate: true, windowUUID: .XCTestDefaultUUID)
        tabManager.normalTabs = normalTabs
        tabManager.privateTabs = [privateTab]
        let (subject, _) = createSubject(featureEnabled: true)
        let controller = try XCTUnwrap(subject.tabGroupsController)

        for selectedTab in [privateTab, normalTabs[0]] {
            tabManager.selectedTab = selectedTab
            recorder.dispatchedModernActions.removeAll()

            controller.onChange?(controller.state)

            let counts = recorder.dispatchedModernActions.compactMap { action -> Int? in
                guard let action = action as? ToolbarModernAction,
                      case .numberOfTabsChanged(let count) = action else { return nil }
                return count
            }
            XCTAssertEqual(counts, [selectedTab.isPrivate ? 1 : 3])
        }
    }

    func testFlagEnabled_sizesPanelBeforeNavigationToolbarIsLaidOut() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Native glass toolbars require iOS 26.") }
        let (subject, navigation) = createSubject(featureEnabled: true, theme: NovaLightTheme())
        subject.viewWillAppear(false)
        subject.view.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        navigation.toolbar.frame = .zero

        subject.viewDidLayoutSubviews()

        let toolbar = try XCTUnwrap(subject.tabGroupsNativeToolbar)
        let panel = try XCTUnwrap(toolbar.items.compactMap { $0.customView as? TabGroupsTrayGlassPanel }.first)
        XCTAssertEqual(panel.intrinsicContentSize.width, 241, accuracy: 0.5)
    }

    func testFlagEnabled_privateToolbarUsesFullSelectorWidth() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Native glass toolbars require iOS 26.") }
        let (subject, navigation) = createSubject(featureEnabled: true,
                                                  selectedPanel: .privateTabs,
                                                  theme: NovaLightTheme())
        subject.viewWillAppear(false)
        subject.view.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        navigation.toolbar.frame = .zero

        subject.viewDidLayoutSubviews()

        let toolbar = try XCTUnwrap(subject.tabGroupsNativeToolbar)
        let panel = try XCTUnwrap(toolbar.items.compactMap { $0.customView as? TabGroupsTrayGlassPanel }.first)
        XCTAssertEqual(panel.intrinsicContentSize.width, 241, accuracy: 0.5)
    }

    func testFlagEnabled_syncPanelKeepsSyncSelectionAndHidesGroupsTitle() throws {
        let (subject, navigation) = createSubject(featureEnabled: true, selectedPanel: .syncedTabs)

        subject.viewWillAppear(false)

        XCTAssertFalse(navigation.isToolbarHidden)
        XCTAssertEqual(subject.tabTrayState.selectedPanel, .syncedTabs)
        XCTAssertEqual(try XCTUnwrap(subject.tabGroupsNativeToolbar).panelSelector.selectedSegmentIndex, 2)
        XCTAssertTrue(try XCTUnwrap(subject.tabGroupsTopHost).view.isHidden)
    }

    func testFlagEnabled_novaUsesNativeGlassForAddButton() throws {
        guard #available(iOS 26.0, *) else { return }
        let theme = NovaLightTheme()
        let (subject, navigation) = createSubject(featureEnabled: true, theme: theme)

        subject.viewWillAppear(false)

        let toolbar = try XCTUnwrap(subject.tabGroupsNativeToolbar)
        let addButton = try XCTUnwrap(toolbar.items.first {
            $0.accessibilityIdentifier == "tabGroupsTray.addTab"
        })
        XCTAssertFalse(navigation.isToolbarHidden)
        XCTAssertEqual(subject.toolbarItems?.count, 3)
        let container = try XCTUnwrap(addButton.customView as? TabGroupsTrayNativeToolbar.GlassButtonContainer)
        let button = container.button
        XCTAssertEqual(button.configuration?.baseForegroundColor, theme.colors.textPrimary)
        XCTAssertEqual(button.accessibilityLabel, String.TabGroups.Accessibility.NewTabButton)
        XCTAssertTrue(addButton.hidesSharedBackground)
    }

    func testDeletingGroupRebuildsCachedGridFromTheSurvivingWindowTabs() async throws {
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
        defer { windows.windowWillClose(uuid: manager.windowUUID) }
        trackForMemoryLeaks(manager)
        let survivor = manager.addTab(zombie: true)
        let group = try groupManager.createGroup(title: "Audit")
        let removed = manager.addTab(zombie: true, groupID: group)
        let cachedState = TabsPanelState(windowUUID: manager.windowUUID).copy(tabs: manager.normalTabs.map {
            TabModel.emptyState(tabUUID: $0.tabUUID, title: $0.tabUUID)
        })
        let recorder = MockStoreForMiddleware(state: AppState())
        StoreTestUtilityHelper.setupStore(with: recorder)
        defer { StoreTestUtilityHelper.resetStore() }
        let (subject, _) = createSubject(featureEnabled: true, manager: manager)
        let panel = try XCTUnwrap(subject.childPanelControllers.compactMap {
            $0.topViewController as? TabDisplayPanelViewController
        }.first { $0.panelType == .tabs })
        panel.tabDisplayView.newState(state: cachedState)
        subject.tabGroupsController?.selectGroup(id: group)
        XCTAssertEqual(panel.tabDisplayView.tabsState.tabs.map(\.tabUUID), [removed.tabUUID])
        recorder.dispatchedModernActions.removeAll()

        subject.performGroupOperation(group, kind: .delete)

        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [survivor.tabUUID])
        XCTAssertTrue(panel.tabDisplayView.tabsState.tabs.contains { $0.tabUUID == removed.tabUUID })
        let request = try XCTUnwrap(recorder.dispatchedModernActions.last as? TabPanelViewModernAction)
        let state = AppState(presentedComponents: PresentedComponentsState(components: [.tabsPanel(cachedState)]))
        let middleware = TabManagerMiddleware(profile: profile, windowManager: windows)
        middleware.modernProvider(state, request, manager.windowUUID)
        let refresh = try XCTUnwrap(recorder.dispatchedActions.last as? TabPanelMiddlewareAction)
        let refreshed = TabsPanelState.legacyReducer(cachedState, refresh)
        panel.tabDisplayView.newState(state: refreshed)

        XCTAssertEqual(refreshed.tabs.map(\.tabUUID), manager.normalTabs.map(\.tabUUID))
        XCTAssertEqual(panel.tabDisplayView.tabsState.tabs.map(\.tabUUID), [survivor.tabUUID])
        XCTAssertFalse(panel.tabDisplayView.tabsState.tabs.contains { $0.tabUUID == removed.tabUUID })
    }

    func testDismissedTray_releasesWhileSelectionAndGroupCallbacksRemainAlive() throws {
        weak var releasedSubject: TabTrayViewController?
        var source: TabDisplayView?
        var controller: TabGroupsController?
        autoreleasepool {
            let (subject, navigation) = createSubject(featureEnabled: true)
            releasedSubject = subject
            source = subject.childPanelControllers.compactMap {
                ($0.topViewController as? TabDisplayPanelViewController)?.tabDisplayView
            }.first
            controller = subject.tabGroupsController
            subject.unsubscribeFromRedux()
            navigation.setViewControllers([], animated: false)
        }

        XCTAssertNotNil(source?.onSelectionChange)
        XCTAssertNotNil(controller?.onChange)
        XCTAssertNil(releasedSubject)
        source?.onSelectionChange?()
        if let controller { controller.onChange?(controller.state) }
    }

    func testGroupMenu_selectTabsStartsSelectionAndFinishSelectionEndsIt() throws {
        let (subject, _) = createSubject(featureEnabled: true)
        let display = try normalDisplayView(in: subject)

        subject.handleTabGroupsMenuAction(.selectTabs)
        XCTAssertTrue(display.isSelectingTabs)

        subject.handleTabGroupsBarAction(.finishSelection)
        XCTAssertFalse(display.isSelectingTabs)
    }

    func testGroupMenu_closeTabsClosesOnlyTheSelectedGroupsTabs() throws {
        let tabs = makeNormalTabs(count: 3)
        let group = try groupManager.createGroup(title: "Work")
        groupManager.assign([tabs[0], tabs[1]], to: group)
        let (subject, _) = createSubject(featureEnabled: true)
        subject.tabGroupsController?.selectGroup(id: group)

        subject.handleTabGroupsMenuAction(.closeTabs)

        XCTAssertEqual(tabManager.removeTabsCalledWith.map { $0.map(\.tabUUID) }, [[tabs[0].tabUUID, tabs[1].tabUUID]])
    }

    func testGroupMenu_closeTabsOlderThanKeepsRecentTabs() throws {
        let tabs = makeNormalTabs(count: 2)
        tabs[0].lastExecutedTime = Date().addingTimeInterval(-3 * 24 * 60 * 60).toTimestamp()
        tabs[1].lastExecutedTime = Date().toTimestamp()
        let (subject, _) = createSubject(featureEnabled: true)

        subject.handleTabGroupsMenuAction(.closeTabsOlderThan(.oneDay))

        XCTAssertEqual(tabManager.removeTabsCalledWith.map { $0.map(\.tabUUID) }, [[tabs[0].tabUUID]])
    }

    func testGroupMenu_ungroupAndDeleteAskForConfirmationFirst() throws {
        let group = try groupManager.createGroup(title: "Work")
        let (subject, navigation) = createSubject(featureEnabled: true, tracksMemoryLeaks: false)
        showInWindow(navigation)
        subject.tabGroupsController?.selectGroup(id: group)
        let expectedTitles: [(TabGroupsContextMenuAction, TabGroupsConfirmationViewModel.Kind)] = [
            (.ungroup, .ungroup), (.deleteGroup, .delete)
        ]

        for (action, kind) in expectedTitles {
            subject.handleTabGroupsMenuAction(action)

            let alert = try XCTUnwrap(settledPresentation(on: navigation) as? UIAlertController)
            XCTAssertEqual(alert.title, TabGroupsConfirmationViewModel(groupName: "Work", tabCount: 0, kind: kind).title)
            XCTAssertEqual(groupManager.groups.map(\.id), [group])
            dismissPresentation(on: navigation)
        }
    }

    func testSelectionBar_showSelectionsPresentsOnlyTheSelectedTabs() throws {
        let tabs = makeNormalTabs(count: 2)
        let (subject, navigation) = createSubject(featureEnabled: true, tracksMemoryLeaks: false)
        showInWindow(navigation)
        let display = try selectTabs([tabs[0]], of: tabs, in: subject)

        subject.handleTabGroupsBarAction(.showSelections)

        XCTAssertNotNil(try settledPresentation(on: navigation))
        let selectionView = try XCTUnwrap(subject.tabGroupsSelectionDisplayView)
        XCTAssertTrue(selectionView.showsOnlySelectedTabs)
        XCTAssertEqual(selectionView.selectionProvider?(), display.selectedTabIDs)
    }

    func testSelectionBar_createGroupFromSelectionOpensTheGroupEditor() throws {
        let tabs = makeNormalTabs(count: 2)
        let (subject, navigation) = createSubject(featureEnabled: true, tracksMemoryLeaks: false)
        showInWindow(navigation)
        _ = try selectTabs([tabs[1]], of: tabs, in: subject)

        subject.handleTabGroupsBarAction(.createGroupFromSelection)

        XCTAssertTrue(try settledPresentation(on: navigation) is UIHostingController<TabGroupEditorView>)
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

    private func selectTabs(_ selected: [Tab], of tabs: [Tab], in subject: TabTrayViewController) throws -> TabDisplayView {
        let display = try normalDisplayView(in: subject)
        let models = tabs.map { TabModel.emptyState(tabUUID: $0.tabUUID, title: "Example") }
        display.newState(state: display.tabsState.copy(tabs: models))
        subject.handleTabGroupsMenuAction(.selectTabs)
        selected.forEach { display.toggleTabSelection($0.tabUUID) }
        subject.view.layoutIfNeeded()
        return display
    }

    /// Hosts the tray in a window so it can present. A tray hosted this way stays alive past the leak check,
    /// with or without Tab Groups, so these subjects are created with `tracksMemoryLeaks: false`.
    private func showInWindow(_ navigation: UINavigationController) {
        var window: UIWindow? = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        window?.rootViewController = navigation
        window?.makeKeyAndVisible()
        addTeardownBlock { @MainActor [weak self, weak navigation] in
            if let navigation { self?.dismissPresentation(on: navigation) }
            window?.isHidden = true
            window?.rootViewController = nil
            window = nil
        }
    }

    private func settledPresentation(on navigation: UINavigationController) throws -> UIViewController {
        let presented = try XCTUnwrap(navigation.presentedViewController)
        spinRunLoop { !presented.isBeingPresented }
        return presented
    }

    private func dismissPresentation(on navigation: UINavigationController) {
        navigation.dismiss(animated: false)
        spinRunLoop { navigation.presentedViewController == nil }
    }

    private func spinRunLoop(until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(2)
        while !condition(), Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }

    private func createSubject(featureEnabled: Bool,
                               manager: (any TabManager)? = nil,
                               selectedPanel: TabTrayPanelType = .tabs,
                               theme: Theme = LightTheme(),
                               tracksMemoryLeaks: Bool = true,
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
        let manager: any TabManager = manager ?? tabManager
        subject.tabManager = manager
        subject.tabGroupsController = manager.tabGroupManager.map {
            TabGroupsController(groupManager: $0, windowUUID: .XCTestDefaultUUID, tabManager: manager)
        }
        subject.childPanelControllers = makeChildPanels()
        let normalPanel = subject.childPanelControllers.compactMap {
            $0.topViewController as? TabDisplayPanelViewController
        }.first { $0.panelType == .tabs }
        normalPanel?.tabGroupsController = subject.tabGroupsController
        subject.setupOpenPanel(panelType: selectedPanel)
        subject.setupTabGroupsUI()
        let navigation = DismissableNavigationViewController(rootViewController: subject)
        if tracksMemoryLeaks { trackForMemoryLeaks(subject, file: file, line: line) }
        return (subject, navigation)
    }

    private func preparePrivateSelection() -> (Tab, Tab) {
        let normalTab = MockTab(profile: makeProfile(), windowUUID: tabManager.windowUUID)
        let privateTab = MockTab(profile: makeProfile(), isPrivate: true, windowUUID: tabManager.windowUUID)
        tabManager.normalTabs = [normalTab]
        tabManager.privateTabs = [privateTab]
        tabManager.tabsByUUID[normalTab.tabUUID] = normalTab
        tabManager.selectedTab = privateTab
        return (normalTab, privateTab)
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
