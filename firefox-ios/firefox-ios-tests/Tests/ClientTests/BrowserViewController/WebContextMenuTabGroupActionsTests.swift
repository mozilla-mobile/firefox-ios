// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Shared
import UIKit
import WebKit
import TabDataStore
import XCTest

@testable import Client

@MainActor
final class WebContextMenuTabGroupActionsTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
    }

    override func tearDown() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testNoGroupsOffersDirectCreation() throws {
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        addGroupActions(to: subject, tab: tab, groups: [])

        let actions = subject.build()
        let action = try XCTUnwrap(actions.first as? UIAction)
        let expectedImage = try XCTUnwrap(UIImage(systemName: "arrow.up.forward.square")?.pngData())
        XCTAssertEqual(actions.count, 1)
        XCTAssertEqual(action.title, String.TabGroups.OpenInNewTabGroup)
        XCTAssertEqual(try XCTUnwrap(action.image?.pngData()), expectedImage)
    }

    func testGroupsOfferUngroupedAndNamedDestinationsWithoutPrivateTabs() throws {
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        let group = TabGroup(title: "Houses", icon: .sfSymbol("house.fill"))
        addGroupActions(to: subject, tab: tab, groups: [group], ungroupedTabCount: 1)

        let menu = try XCTUnwrap(subject.build().first as? UIMenu)
        let sections = menu.children.compactMap { $0 as? UIMenu }
        let actions = sections.flatMap { $0.children.compactMap { $0 as? UIAction } }
        XCTAssertEqual(menu.title, String.TabGroups.OpenInTabGroup)
        XCTAssertEqual(sections.map(\.children.count), [1, 1, 1])
        XCTAssertEqual(actions.map(\.title),
                       [String(format: String.TabGroups.UngroupedTabsTitle, "1"),
                        "Houses", String.TabGroups.NewTabGroupMenu])
        let expectedPhone = try XCTUnwrap(UIImage(named: StandardImageIdentifiers.Large.deviceMobileGradient)?.pngData())
        let expectedNewGroup = try XCTUnwrap(UIImage(named: StandardImageIdentifiers.Large.newTabGroup)?.pngData())
        XCTAssertEqual(try XCTUnwrap(actions[0].image?.pngData()), expectedPhone)
        XCTAssertEqual(actions[0].image?.renderingMode, .alwaysOriginal)
        XCTAssertNotNil(actions[1].image)
        XCTAssertEqual(try XCTUnwrap(actions[2].image?.pngData()), expectedNewGroup)
    }

    func testFlagOffPreservesExistingActions() {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        let url = URL(string: "https://example.com")!
        subject.addOpenInNewTab(url: url, currentTab: tab, addTab: { _, _, _ in })
        addGroupActions(to: subject, tab: tab, groups: [TabGroup(title: "Houses")])

        XCTAssertEqual(subject.build().compactMap { ($0 as? UIAction)?.title }, [String.ContextMenuOpenInNewTab])
    }

    func testOpenInNewTab_identifiesTheInheritedGroup() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("UIAction subtitles require iOS 16.") }
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        subject.addOpenInNewTab(url: URL(string: "https://example.com")!,
                                currentTab: tab,
                                groupTitle: "Houses",
                                addTab: { _, _, _ in })

        let action = try XCTUnwrap(subject.build().first as? UIAction)

        XCTAssertEqual(action.title, String.ContextMenuOpenInNewTab)
        XCTAssertEqual(action.subtitle, "Houses")
    }

    func testOpenInNewTab_withoutGroup_hasNoSubtitle() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("UIAction subtitles require iOS 16.") }
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        subject.addOpenInNewTab(url: URL(string: "https://example.com")!, currentTab: tab, addTab: { _, _, _ in })

        XCTAssertNil(try XCTUnwrap(subject.build().first as? UIAction).subtitle)
    }

    func testOpenInNewTab_withFeatureDisabled_hidesGroupSubtitle() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("UIAction subtitles require iOS 16.") }
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        subject.addOpenInNewTab(url: URL(string: "https://example.com")!,
                                currentTab: tab,
                                groupTitle: "Houses",
                                addTab: { _, _, _ in })

        XCTAssertNil(try XCTUnwrap(subject.build().first as? UIAction).subtitle)
    }

    func testOpenInNewTab_withPrivateTab_hidesGroupSubtitle() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("UIAction subtitles require iOS 16.") }
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), isPrivate: true, windowUUID: .XCTestDefaultUUID)
        subject.addOpenInNewTab(url: URL(string: "https://example.com")!,
                                currentTab: tab,
                                groupTitle: "Houses",
                                addTab: { _, _, _ in })

        XCTAssertNil(try XCTUnwrap(subject.build().first as? UIAction).subtitle)
    }

    func testPrivateMenusDoNotOfferGrouping() {
        let privateTab = MockTab(profile: makeProfile(), isPrivate: true, windowUUID: .XCTestDefaultUUID)
        let web = WebContextMenuActionsProvider(menuType: .web)
        let image = WebContextMenuActionsProvider(menuType: .image)
        addGroupActions(to: web, tab: privateTab, groups: [TabGroup(title: "Houses")])
        addGroupActions(to: image, tab: privateTab, groups: [TabGroup(title: "Houses")])

        XCTAssertTrue(web.build().isEmpty)
        XCTAssertTrue(image.build().isEmpty)
    }

    func testLinkedImageMenusOfferGrouping() throws {
        let subject = WebContextMenuActionsProvider(menuType: .image)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        addGroupActions(to: subject, tab: tab, groups: [TabGroup(title: "Houses")])

        let menu = try XCTUnwrap(subject.build().first as? UIMenu)
        XCTAssertEqual(menu.title, String.TabGroups.OpenInTabGroup)
    }

    func testEndSection_groupsPreviousActionsInline() throws {
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        let url = URL(string: "https://example.com")!
        subject.addOpenInNewTab(url: url, currentTab: tab, addTab: { _, _, _ in })
        subject.addOpenInNewPrivateTab(url: url, currentTab: tab, addTab: { _, _, _ in })
        subject.endSection()
        subject.addCopyLink(url: url)

        let actions = subject.build()
        let section = try XCTUnwrap(actions.first as? UIMenu)
        XCTAssertEqual(actions.count, 2)
        XCTAssertTrue(section.options.contains(.displayInline))
        XCTAssertEqual(section.children.compactMap { ($0 as? UIAction)?.identifier.rawValue },
                       ["linkContextMenu.openInNewTab", "linkContextMenu.openInNewPrivateTab"])
        XCTAssertTrue(actions[1] is UIAction)
    }

    func testEndSection_withFeatureDisabled_keepsFlatMenu() {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        let url = URL(string: "https://example.com")!
        subject.addOpenInNewTab(url: url, currentTab: tab, addTab: { _, _, _ in })
        subject.endSection()
        subject.addCopyLink(url: url)

        XCTAssertEqual(subject.build().compactMap { ($0 as? UIAction)?.title },
                       [String.ContextMenuOpenInNewTab, String.ContextMenuCopyLink])
    }

    func testJavascriptLinksDoNotOfferGrouping() {
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        subject.addOpenInTabGroup(url: URL(string: "javascript:void(0)")!,
                                  currentTab: tab,
                                  groups: [],
                                  ungroupedTabCount: 0,
                                  openInGroup: { _, _ in XCTFail("Unexpected destination") },
                                  openInNewGroup: { _ in XCTFail("Unexpected group creation") })

        XCTAssertTrue(subject.build().isEmpty)
    }

    @available(iOS 16.0, *)
    func testDirectCreationOpensOriginalLink() throws {
        let subject = WebContextMenuActionsProvider(menuType: .web)
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        let url = URL(string: "https://example.com/linked-page")!
        var openedURL: URL?
        subject.addOpenInTabGroup(url: url,
                                  currentTab: tab,
                                  groups: [],
                                  ungroupedTabCount: 0,
                                  openInGroup: { _, _ in XCTFail("Unexpected destination") },
                                  openInNewGroup: { openedURL = $0 })

        let action = try XCTUnwrap(subject.build().first as? UIAction)
        action.performWithSender(nil, target: nil)

        XCTAssertEqual(openedURL, url)
    }

    @available(iOS 16.0, *)
    func testDestinationHandlerSurvivesProviderAndRechecksFeatureFlag() throws {
        let tab = MockTab(profile: makeProfile(), windowUUID: .XCTestDefaultUUID)
        let group = TabGroup(title: "Houses")
        let url = URL(string: "https://example.com")!
        var openedURL: URL?
        var openedGroupID: TabGroupID?
        let menu: UIMenu
        do {
            let subject = WebContextMenuActionsProvider(menuType: .web)
            subject.addOpenInTabGroup(url: url,
                                      currentTab: tab,
                                      groups: [group],
                                      ungroupedTabCount: 2,
                                      openInGroup: { openedURL = $0; openedGroupID = $1 },
                                      openInNewGroup: { _ in XCTFail("Unexpected group creation") })
            menu = try XCTUnwrap(subject.build().first as? UIMenu)
        }
        let groupSection = try XCTUnwrap(menu.children[1] as? UIMenu)
        let action = try XCTUnwrap(groupSection.children.first as? UIAction)
        action.performWithSender(nil, target: nil)
        XCTAssertEqual(openedURL, url)
        XCTAssertEqual(openedGroupID, group.id)

        openedURL = nil
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }
        action.performWithSender(nil, target: nil)
        XCTAssertNil(openedURL)
    }

    private func addGroupActions(to subject: WebContextMenuActionsProvider,
                                 tab: Tab,
                                 groups: [TabGroup],
                                 ungroupedTabCount: Int = 0) {
        subject.addOpenInTabGroup(url: URL(string: "https://example.com")!,
                                  currentTab: tab,
                                  groups: groups,
                                  ungroupedTabCount: ungroupedTabCount,
                                  openInGroup: { _, _ in },
                                  openInNewGroup: { _ in })
    }
}

final class BrowserTabGroupLinkActionsTests: TabManagerTestsBase {
    @MainActor private lazy var navigationDelegate = LinkOpeningNavigationDelegate()

    override func setUp() async throws {
        try await super.setUp()
        await DependencyHelperMock().bootstrapDependencies()
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true) }
        await MainActor.run {
            StoreTestUtilityHelper.setupStore(with: MockStoreForMiddleware(state: AppState()))
        }
    }

    override func tearDown() async throws {
        await MainActor.run {
            TabGroupsSessionStore.removeController(for: .XCTestDefaultUUID)
            StoreTestUtilityHelper.resetStore()
        }
        FxNimbus.shared.features.tabGroupsFeature.with { variables in TabGroupsFeature(variables) }
        try await super.tearDown()
    }

    @available(iOS 16.0, *)
    @MainActor
    func testCreateActions_newTabGroupForwardsOriginalLinkToNavigationHandler() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let tab = manager.addTab(zombie: true)
        manager.selectTab(tab)
        let browser = createBrowser(tabManager: manager)
        let navigationHandler = MockBrowserCoordinator()
        browser.navigationHandler = navigationHandler
        let url = URL(string: "https://example.com/linked-page")!
        let actions = browser.createActions(isPrivate: false,
                                            url: url,
                                            addTab: { _, _, _ in XCTFail("Unexpected tab creation") },
                                            title: "Linked Page",
                                            image: nil,
                                            currentTab: tab,
                                            webView: WKWebView())
        let openSection = try XCTUnwrap(actions.first as? UIMenu)
        let newGroup = try XCTUnwrap(openSection.children.compactMap { $0 as? UIAction }.first {
            $0.identifier.rawValue == "linkContextMenu.openInNewTabGroup"
        })

        newGroup.performWithSender(nil, target: nil)

        XCTAssertEqual(navigationHandler.showNewTabGroupEditorCalled, 1)
        XCTAssertEqual(navigationHandler.showNewTabGroupEditorURL, url)
        XCTAssertNil(navigationHandler.showNewTabGroupEditorMovingTabID)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [tab.tabUUID])
    }

    @MainActor
    func testCreateActions_linkedImageOffersGroupActionsAboveDivider() throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let tab = manager.addTab(zombie: true)
        manager.selectTab(tab)
        let browser = createBrowser(tabManager: manager)

        let actions = browser.createActions(isPrivate: false,
                                            url: URL(string: "https://example.com/linked-page")!,
                                            addTab: { _, _, _ in },
                                            title: nil,
                                            image: URL(string: "https://example.com/image.png")!,
                                            currentTab: tab,
                                            webView: WKWebView())

        let openSection = try XCTUnwrap(actions.first as? UIMenu)
        XCTAssertTrue(openSection.options.contains(.displayInline))
        XCTAssertEqual(openSection.children.compactMap { ($0 as? UIAction)?.identifier.rawValue },
                       ["linkContextMenu.openInNewTab",
                        "linkContextMenu.openInNewPrivateTab",
                        "linkContextMenu.openInNewTabGroup"])
        XCTAssertEqual((actions[1] as? UIAction)?.identifier.rawValue, "linkContextMenu.bookmarkLink")
    }

    @MainActor
    func testOpenLinkInLocalGroup_addsAndSelectsLinkInRequestedGroup() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        let original = manager.addTab(zombie: true, groupID: groupID)
        let unrelated = manager.addTab(zombie: true)
        manager.selectTab(unrelated)
        let browser = createBrowser(tabManager: manager)
        let selected = expectation(description: "Link selected")
        let observer = LinkOpeningObserver(selection: selected)
        manager.addDelegate(observer)
        let url = URL(string: "https://example.com/linked-page")!

        browser.openLinkInTabGroup(url: url, groupID: groupID)
        await fulfillment(of: [selected], timeout: 5)

        let link = try XCTUnwrap(manager.selectedTab)
        XCTAssertNotEqual(link.tabUUID, original.tabUUID)
        XCTAssertEqual(link.url, url)
        XCTAssertEqual(link.groupID, groupID)
        XCTAssertEqual(manager.memberIDs(of: groupID), [original.tabUUID, link.tabUUID])
        let controller = try XCTUnwrap(TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        XCTAssertEqual(controller.state.selectedGroupID, groupID)
    }

    @MainActor
    func testOpenLinkInForeignGroup_withMultiWindow_addsItInTheHostingWindowAndActivatesIt() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: true) }
        let requesterGroups = TabGroupManager()
        requesterGroups.load([])
        let hostGroups = TabGroupManager()
        hostGroups.load([])
        let requester = createSubject(groupManager: requesterGroups)
        let host = createSubject(windowUUID: UUID(), groupManager: hostGroups)
        let groupID = try hostGroups.createGroup(title: "Other Window")
        let original = host.addTab(zombie: true, groupID: groupID)
        host.selectTab(original)
        let requesterTab = requester.addTab(zombie: true)
        requester.selectTab(requesterTab)
        let windows: WindowManager = AppContainer.shared.resolve()
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: requester), uuid: requester.windowUUID)
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: host), uuid: host.windowUUID)
        let browser = createBrowser(tabManager: requester)
        let activator = RecordingWindowActivator()
        let url = URL(string: "https://example.com/other-window-link")!
        defer { TabGroupsSessionStore.removeController(for: host.windowUUID) }

        browser.openLinkInTabGroup(url: url, groupID: groupID, windowActivator: activator)

        let link = try XCTUnwrap(host.selectedTab)
        XCTAssertEqual(link.groupID, groupID)
        XCTAssertEqual(host.normalTabs.map(\.tabUUID), [original.tabUUID, link.tabUUID])
        XCTAssertEqual(requester.normalTabs.map(\.tabUUID), [requesterTab.tabUUID])
        XCTAssertTrue(requester.selectedTab === requesterTab)
        XCTAssertEqual(activator.activatedWindows, [host.windowUUID])
        let controller = try XCTUnwrap(TabGroupsSessionStore.controller(for: host.windowUUID, tabManager: host))
        XCTAssertEqual(controller.state.selectedGroupID, groupID)
    }

    @MainActor
    func testOpenLinkInForeignGroup_whileHostIsPrivate_addsItWithoutLeavingPrivateBrowsing() async throws {
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: true, multiWindowEnabled: true) }
        let requesterGroups = TabGroupManager()
        requesterGroups.load([])
        let hostGroups = TabGroupManager()
        hostGroups.load([])
        let requester = createSubject(groupManager: requesterGroups)
        let host = createSubject(windowUUID: UUID(), groupManager: hostGroups)
        let groupID = try hostGroups.createGroup(title: "Other Window")
        let original = host.addTab(zombie: true, groupID: groupID)
        let privateTab = host.addTab(zombie: true, isPrivate: true)
        host.selectTab(privateTab)
        let requesterTab = requester.addTab(zombie: true)
        requester.selectTab(requesterTab)
        let windows: WindowManager = AppContainer.shared.resolve()
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: requester), uuid: requester.windowUUID)
        windows.newBrowserWindowConfigured(AppWindowInfo(tabManager: host), uuid: host.windowUUID)
        let browser = createBrowser(tabManager: requester)
        let activator = RecordingWindowActivator()
        let url = URL(string: "https://example.com/private-window-link")!
        defer { TabGroupsSessionStore.removeController(for: host.windowUUID) }

        browser.openLinkInTabGroup(url: url, groupID: groupID, windowActivator: activator)

        XCTAssertTrue(host.selectedTab === privateTab)
        XCTAssertEqual(host.privateTabs.map(\.tabUUID), [privateTab.tabUUID])
        let link = try XCTUnwrap(host.normalTabs.last)
        XCTAssertNotEqual(link.tabUUID, original.tabUUID)
        XCTAssertEqual(link.groupID, groupID)
        XCTAssertEqual(activator.activatedWindows, [host.windowUUID])
    }

    @MainActor
    func testOpenLinkWithoutGroup_createsUngroupedTabAndSelectsUngroupedDestination() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let groupID = try groups.createGroup(title: "Work")
        let original = manager.addTab(zombie: true, groupID: groupID)
        manager.selectTab(original)
        let browser = createBrowser(tabManager: manager)
        let selected = expectation(description: "Ungrouped link selected")
        let observer = LinkOpeningObserver(selection: selected)
        manager.addDelegate(observer)
        let url = URL(string: "https://example.com/ungrouped-link")!

        browser.openLinkInTabGroup(url: url, groupID: nil)
        await fulfillment(of: [selected], timeout: 5)

        let link = try XCTUnwrap(manager.selectedTab)
        XCTAssertEqual(link.url, url)
        XCTAssertNil(link.groupID)
        XCTAssertEqual(manager.memberIDs(of: groupID), [original.tabUUID])
        let controller = try XCTUnwrap(TabGroupsSessionStore.controller(for: manager.windowUUID, tabManager: manager))
        XCTAssertNil(controller.state.selectedGroupID)
    }

    @MainActor
    func testOpenLinkWithFlagOff_doesNotCreateOrSelectTabs() async throws {
        let groups = TabGroupManager()
        groups.load([])
        let manager = createSubject(groupManager: groups)
        let original = manager.addTab(zombie: true)
        manager.selectTab(original)
        let browser = createBrowser(tabManager: manager)
        let selected = expectation(description: "No link selected while disabled")
        selected.isInverted = true
        let observer = LinkOpeningObserver(selection: selected)
        manager.addDelegate(observer)
        FxNimbus.shared.features.tabGroupsFeature.with { _ in TabGroupsFeature(enabled: false) }

        browser.openLinkInTabGroup(url: URL(string: "https://example.com/disabled")!, groupID: nil)
        await fulfillment(of: [selected], timeout: 0.1)

        XCTAssertTrue(manager.selectedTab === original)
        XCTAssertEqual(manager.normalTabs.map(\.tabUUID), [original.tabUUID])
        XCTAssertTrue(observer.addedTabIDs.isEmpty)
    }

    @MainActor
    private func createBrowser(tabManager: TabManagerImplementation,
                               file: StaticString = #filePath,
                               line: UInt = #line) -> BrowserViewController {
        let browser = BrowserViewController(profile: mockProfile, tabManager: tabManager, themeManager: mockThemeManager)
        tabManager.removeDelegate(browser, completion: nil)
        tabManager.setNavigationDelegate(navigationDelegate)
        trackForMemoryLeaks(browser, file: file, line: line)
        return browser
    }
}

@MainActor
private final class LinkOpeningObserver: TabManagerDelegate {
    private let selection: XCTestExpectation
    private(set) var addedTabIDs: [TabUUID] = []

    init(selection: XCTestExpectation) {
        self.selection = selection
    }

    func tabManager(_ tabManager: TabManager, didAddTab tab: Tab, placeNextToParentTab: Bool, isRestoring: Bool) {
        addedTabIDs.append(tab.tabUUID)
    }

    func tabManager(_ tabManager: TabManager,
                    didSelectedTabChange selectedTab: Tab,
                    previousTab: Tab?,
                    isRestoring: Bool) {
        selection.fulfill()
    }
}

private final class LinkOpeningNavigationDelegate: NSObject, WKNavigationDelegate {}
