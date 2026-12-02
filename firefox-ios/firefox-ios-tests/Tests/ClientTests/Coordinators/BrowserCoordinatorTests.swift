// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ComponentLibrary
import Glean
import MozillaAppServices
import Redux
import SwiftUI
import WebKit
import XCTest
import GCDWebServers
import SummarizeKit
import Shared

@testable import Client
@testable import QuickAnswersKit

@MainActor
final class BrowserCoordinatorTests: XCTestCase,
                                     FeatureFlaggable,
                                     StoreTestUtility {
    private var mockRouter: MockRouter!
    private var profile: MockProfile!
    private var featureFlags: MockNimbusFeatureFlags!
    private var overlayModeManager: MockOverlayModeManager!
    private var screenshotService: ScreenshotService!
    private var tabManager: MockTabManager!
    private var applicationHelper: MockApplicationHelper!
    private var glean: MockGleanWrapper!
    private var scrollDelegate: MockStatusBarScrollDelegate!
    private var browserViewController: MockBrowserViewController!
    private var quickAnswersPillTelemetry: MockQuickAnswersReturnPillTelemetry!
    var mockStore: MockStoreForMiddleware<AppState>!
    private var homepageTabStateStore: HomepageTabStateStore!
    private var quickAnswersSessionStorage: QuickAnswersSessionStorage!
    private var wallpaperManager: WallpaperManagerMock!
    private let wallpaperMarketingSlug = "wallpaper-drop-1"
    let windowUUID: WindowUUID = .XCTestDefaultUUID

    override func setUp() async throws {
        try await super.setUp()
        let mockTabManager = MockTabManager()
        self.tabManager = mockTabManager
        profile = makeProfile()
        featureFlags = MockNimbusFeatureFlags()
        DependencyHelperMock().bootstrapDependencies(injectedTabManager: mockTabManager,
                                                     injectedFeatureFlagProvider: featureFlags)
        setIsAppleSummarizerEnabled(false)
        setIsDeeplinkOptimizationRefactorEnabled(false)
        mockRouter = MockRouter(navigationController: MockNavigationController())
        overlayModeManager = MockOverlayModeManager()
        screenshotService = ScreenshotService()
        applicationHelper = MockApplicationHelper()
        glean = MockGleanWrapper()
        quickAnswersSessionStorage = QuickAnswersSessionStorage()
        scrollDelegate = MockStatusBarScrollDelegate()
        browserViewController = MockBrowserViewController(profile: profile, tabManager: tabManager)
        quickAnswersPillTelemetry = MockQuickAnswersReturnPillTelemetry()
        homepageTabStateStore = HomepageTabStateStore()
        wallpaperManager = WallpaperManagerMock()
        setupStore()
    }

    override func tearDown() async throws {
        mockRouter = nil
        profile = nil
        featureFlags = nil
        overlayModeManager = nil
        screenshotService = nil
        tabManager = nil
        applicationHelper = nil
        glean = nil
        scrollDelegate = nil
        browserViewController = nil
        quickAnswersPillTelemetry = nil
        homepageTabStateStore = nil
        quickAnswersSessionStorage = nil
        wallpaperManager = nil
        setWallpaperMarketingSlug("")
        resetStore()
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testInitialState() {
        let subject = createSubject()

        XCTAssertNotNil(subject.browserViewController)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
        XCTAssertEqual(mockRouter.setRootViewControllerCalled, 0)
    }

    func testWithoutLaunchType_startsBrowserOnly() {
        let subject = createSubject()
        subject.start(with: nil)
        // TODO: FXIOS-12947 - Add tests for ToU Feature implementation
        if !featureFlagsProvider.isEnabled(.touFeature) {
            XCTAssertNotNil(mockRouter.rootViewController as? BrowserViewController)
            XCTAssertEqual(mockRouter.setRootViewControllerCalled, 1)
            XCTAssertTrue(subject.childCoordinators.isEmpty)
        }
    }

    func testWithLaunchType_startsLaunchCoordinator() {
        let subject = createSubject()
        subject.start(with: .defaultBrowser)

        XCTAssertNotNil(mockRouter.rootViewController as? BrowserViewController)
        XCTAssertEqual(mockRouter.setRootViewControllerCalled, 1)
        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? LaunchCoordinator)
    }

    func testChildLaunchCoordinatorIsDone_deallocatesAndDismiss() throws {
        let subject = createSubject()
        subject.start(with: .defaultBrowser)

        let childLaunchCoordinator = try XCTUnwrap(subject.childCoordinators[0] as? LaunchCoordinator)
        subject.didFinishLaunch(from: childLaunchCoordinator)

        XCTAssertTrue(subject.childCoordinators.isEmpty)
        XCTAssertEqual(mockRouter.dismissCalled, 1)
    }

    // MARK: - Show homepage

    func testShowHomepage_addsOneHomepageOnly() {
        let subject = createSubject()
        subject.showHomepage(overlayManager: overlayModeManager,
                             isZeroSearch: true,
                             statusBarScrollDelegate: scrollDelegate,
                             toastContainer: UIView())

        let secondHomepage = HomepageViewController(windowUUID: windowUUID,
                                                    tabManager: MockTabManager(),
                                                    overlayManager: overlayModeManager,
                                                    toastContainer: UIView())
        XCTAssertFalse(subject.browserViewController.contentContainer.canAdd(content: secondHomepage))
        XCTAssertNotNil(subject.homepageViewController)
        XCTAssertNil(subject.webviewController)
    }

    func testShowHomepage_reuseExistingHomepage() {
        let subject = createSubject()
        subject.showHomepage(overlayManager: overlayModeManager,
                             isZeroSearch: true,
                             statusBarScrollDelegate: scrollDelegate,
                             toastContainer: UIView())
        let firstHomepage = subject.homepageViewController
        XCTAssertNotNil(subject.homepageViewController)

        subject.showHomepage(overlayManager: overlayModeManager,
                             isZeroSearch: true,
                             statusBarScrollDelegate: scrollDelegate,
                             toastContainer: UIView())
        let secondHomepage = subject.homepageViewController
        XCTAssertEqual(firstHomepage, secondHomepage)
    }

    func testShowHomepage_whenAlreadyEmbedded_doesNotRestoreScrollOffset() throws {
        let tab = MockTab(profile: profile, windowUUID: windowUUID)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        homepageTabStateStore.updateState(for: tab.tabUUID) { $0.scrollOffsetY = 180 }
        let subject = createSubject()

        subject.showHomepage(
            overlayManager: overlayModeManager,
            isZeroSearch: true,
            statusBarScrollDelegate: scrollDelegate,
            toastContainer: UIView()
        )

        let homepageViewController = try XCTUnwrap(subject.homepageViewController)
        let collectionView = try XCTUnwrap(
            homepageViewController.view.subviews.first(where: { $0 is UICollectionView }) as? UICollectionView
        )
        collectionView.contentOffset = CGPoint(x: 0, y: 75)

        subject.showHomepage(
            overlayManager: overlayModeManager,
            isZeroSearch: true,
            statusBarScrollDelegate: scrollDelegate,
            toastContainer: UIView()
        )

        XCTAssertEqual(collectionView.contentOffset.y, 75)
    }

    // MARK: - Show new homepage

    func testShowNewHomepage_setsProperViewController() {
        let subject = createSubject()
        subject.showHomepage(
            overlayManager: overlayModeManager,
            isZeroSearch: false,
            statusBarScrollDelegate: scrollDelegate,
            toastContainer: UIView()
        )

        XCTAssertNotNil(subject.homepageViewController)
        XCTAssertNil(subject.webviewController)
    }

    func testShowNewHomepage_hasSameInstance() {
        let subject = createSubject()
        subject.showHomepage(
            overlayManager: overlayModeManager,
            isZeroSearch: false,
            statusBarScrollDelegate: scrollDelegate,
            toastContainer: UIView()
        )
        let firstHomepage = subject.homepageViewController
        XCTAssertNotNil(subject.homepageViewController)

        subject.showHomepage(
            overlayManager: overlayModeManager,
            isZeroSearch: false,
            statusBarScrollDelegate: scrollDelegate,
            toastContainer: UIView()
        )
        let secondHomepage = subject.homepageViewController
        XCTAssertEqual(firstHomepage, secondHomepage)
    }

    // MARK: - Show webview

    func testShowWebview_embedNewWebview() {
        let webview = WKWebView()
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.show(webView: webview)

        XCTAssertNotNil(subject.webviewController)
        XCTAssertEqual(browserViewController.embedContentCalled, 1)
        XCTAssertEqual(browserViewController.saveEmbeddedContent?.contentType, .webview)
    }

    func testShowWebview_reuseExistingWebview() {
        let webview = WKWebView()
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.show(webView: webview)
        let firstWebview = subject.webviewController
        XCTAssertNotNil(firstWebview)

        subject.show(webView: webview)
        let secondWebview = subject.webviewController

        XCTAssertEqual(firstWebview, secondWebview)
        XCTAssertEqual(browserViewController.embedContentCalled, 1)
        XCTAssertEqual(browserViewController.frontEmbeddedContentCalled, 1)
        XCTAssertEqual(browserViewController.saveEmbeddedContent?.contentType, .webview)
    }

    func testShowWebview_setsScreenshotService() {
        let webview = WKWebView()
        let subject = createSubject()
        subject.show(webView: webview)

        XCTAssertNotNil(screenshotService.screenshotableView)
    }

    func testShowWebview_popsShortcutLibrary() {
        let webview = WKWebView()
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showShortcutsLibrary()

        subject.show(webView: webview)

        XCTAssertEqual(mockRouter.popViewControllerCalled, 1)
    }

    func testShowWebview_whenVPNOnboardingIsEligible_addsVPNOnboardingChild() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("The VPN onboarding sheet requires iOS 17") }
        featureFlags.enabledFlags = [.vpnFeature, .vpnOnboardingSheet]
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: false)
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.show(webView: WKWebView())

        XCTAssertTrue(subject.childCoordinators.contains { $0 is VPNOnboardingCoordinator })
    }

    // MARK: - Engagement sheets

    func testShowHomepage_whenWallpaperEngagementIsEligible_presentsWallpaperSheetOnNextRunLoop() async {
        enableWallpaperEngagement()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController

        showHomepage(on: subject)

        XCTAssertTrue(subject.childCoordinators.contains { $0 is WallpaperEngagementCoordinator })
        XCTAssertEqual(mockRouter.presentCalled, 0)
        await waitForNextRunLoop()
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    func testShowHomepage_whenWallpaperEngagementIsEligible_setsSelfAsWallpaperDelegate() throws {
        enableWallpaperEngagement()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController

        showHomepage(on: subject)

        let wallpaperCoordinator = try XCTUnwrap(
            subject.childCoordinators.compactMap { $0 as? WallpaperEngagementCoordinator }.first
        )
        XCTAssertTrue(wallpaperCoordinator.delegate === subject)
    }

    func testShowHomepage_whenSomethingIsPresentedBeforeWallpaperStarts_removesWallpaperChild() async {
        enableWallpaperEngagement()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController

        showHomepage(on: subject)
        mockRouter.present(UIViewController(), animated: false, completion: nil)
        await waitForNextRunLoop()

        XCTAssertFalse(subject.childCoordinators.contains { $0 is WallpaperEngagementCoordinator })
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    func testShowWebview_whenSomethingIsPresentedBeforeVPNOnboardingStarts_removesVPNOnboardingChild() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("The VPN onboarding sheet requires iOS 17") }
        enableVPNOnboarding()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: false)
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.show(webView: WKWebView())
        mockRouter.present(UIViewController(), animated: false, completion: nil)
        await waitForNextRunLoop()

        XCTAssertFalse(subject.childCoordinators.contains { $0 is VPNOnboardingCoordinator })
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    func testShowWebview_whenWallpaperSheetIsPending_doesNotShowVPNOnboarding() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("The VPN onboarding sheet requires iOS 17") }
        enableWallpaperEngagement()
        enableVPNOnboarding()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController

        showHomepage(on: subject)
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: false)
        subject.show(webView: WKWebView())
        await waitForNextRunLoop()

        XCTAssertFalse(subject.childCoordinators.contains { $0 is VPNOnboardingCoordinator })
        XCTAssertEqual(mockRouter.presentCalled, 0)
    }

    func testShowWebview_whenWallpaperSheetIsShown_doesNotShowVPNOnboarding() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("The VPN onboarding sheet requires iOS 17") }
        enableWallpaperEngagement()
        enableVPNOnboarding()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        showHomepage(on: subject)
        await waitForNextRunLoop()

        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: false)
        subject.show(webView: WKWebView())

        XCTAssertFalse(subject.childCoordinators.contains { $0 is VPNOnboardingCoordinator })
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    func testShowWebview_afterWallpaperSheetIsDismissed_showsVPNOnboarding() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("The VPN onboarding sheet requires iOS 17") }
        enableWallpaperEngagement()
        enableVPNOnboarding()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        showHomepage(on: subject)
        await waitForNextRunLoop()
        mockRouter.dismiss(animated: false, completion: nil)
        try XCTUnwrap(mockRouter.presentedViewController as? NativeBottomSheetViewController).onDidDismiss?()

        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: false)
        subject.show(webView: WKWebView())
        await waitForNextRunLoop()

        XCTAssertTrue(subject.childCoordinators.contains { $0 is VPNOnboardingCoordinator })
        XCTAssertEqual(mockRouter.presentCalled, 2)
    }

    func testShowHomepage_afterVPNOnboardingIsDismissed_showsWallpaperSheet() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("The VPN onboarding sheet requires iOS 17") }
        enableWallpaperEngagement()
        enableVPNOnboarding()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: false)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.show(webView: WKWebView())
        await waitForNextRunLoop()
        mockRouter.dismiss(animated: false, completion: nil)
        try XCTUnwrap(mockRouter.presentedViewController as? OnboardingSheetViewController).onDidDismiss?()

        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: true)
        showHomepage(on: subject)
        await waitForNextRunLoop()

        XCTAssertTrue(subject.childCoordinators.contains { $0 is WallpaperEngagementCoordinator })
        XCTAssertEqual(mockRouter.presentCalled, 2)
    }

    func testShowHomepage_whenVPNOnboardingIsShown_doesNotShowWallpaperSheet() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("The VPN onboarding sheet requires iOS 17") }
        enableWallpaperEngagement()
        enableVPNOnboarding()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: false)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.show(webView: WKWebView())
        await waitForNextRunLoop()

        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: true)
        showHomepage(on: subject)
        await waitForNextRunLoop()

        XCTAssertFalse(subject.childCoordinators.contains { $0 is WallpaperEngagementCoordinator })
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    func testShowWebview_whenTabTrayIsShown_doesNotShowVPNOnboarding() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("The VPN onboarding sheet requires iOS 17") }
        enableVPNOnboarding()
        tabManager.selectedTab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: false)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showTabTray(selectedPanel: .tabs)

        subject.show(webView: WKWebView())

        XCTAssertFalse(subject.childCoordinators.contains { $0 is VPNOnboardingCoordinator })
    }

    // MARK: - Continuous onboarding

    func testBrowserHasLoaded_checksOnboardingCardsOnlyAfterAccountManagerIsInitialized() async {
        featureFlags.enabledFlags.insert(.multiDayOnboarding)
        profile.prefs.setInt(1, forKey: PrefsKeys.IntroSeen)
        profile.prefs.setInt(7, forKey: PrefsKeys.onboardingActiveDayCount)
        let eventQueue = EventQueue<AppEvent>(mainQueue: MockDispatchQueue())
        let subject = createSubject(eventQueue: eventQueue)

        let cardsChecked = NSPredicate { [profile] _, _ in
            profile?.prefs.intForKey(PrefsKeys.onboardingLastCardActiveDay) == 7
        }

        subject.browserHasLoaded()
        let notCheckedBeforeInit = XCTNSPredicateExpectation(predicate: cardsChecked, object: .none)
        notCheckedBeforeInit.isInverted = true
        await fulfillment(of: [notCheckedBeforeInit], timeout: 1.0)

        eventQueue.signal(event: .accountManagerInitialized)
        let checkedAfterInit = XCTNSPredicateExpectation(predicate: cardsChecked, object: .none)
        await fulfillment(of: [checkedAfterInit], timeout: 3.0)
    }

    // MARK: - BrowserNavigationHandler

    func testShowNewTabGroupEditor_presentsLargePageSheet() async throws {
        let subject = try await createTabGroupEditorSubject()

        subject.showNewTabGroupEditor()

        let host = try XCTUnwrap(mockRouter.presentedViewController as? UIHostingController<TabGroupEditorView>)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertEqual(host.modalPresentationStyle, .pageSheet)
        let sheet = try XCTUnwrap(host.sheetPresentationController)
        XCTAssertEqual(sheet.detents.count, 1)
        if #available(iOS 16.0, *) {
            XCTAssertEqual(sheet.detents.map(\.identifier), [.large])
        }
        XCTAssertTrue(subject.childCoordinators.isEmpty)
        XCTAssertTrue(groupRequests().isEmpty)
    }

    func testShowNewTabGroupEditor_whenFeatureDisabled_doesNotPresentOrSave() async throws {
        let subject = try await createTabGroupEditorSubject()
        featureFlags.enabledFlags.remove(.tabGroups)

        subject.showNewTabGroupEditor()

        XCTAssertEqual(mockRouter.presentCalled, 0)
        featureFlags.enabledFlags.insert(.tabGroups)
        subject.showNewTabGroupEditor()
        let host = try XCTUnwrap(mockRouter.presentedViewController as? UIHostingController<TabGroupEditorView>)
        featureFlags.enabledFlags.remove(.tabGroups)

        host.rootView.onSave("Work", TabGroup.defaultIcon, TabGroupColorPalette.defaultColor)

        XCTAssertTrue(groupRequests().isEmpty)
        XCTAssertEqual(mockRouter.dismissCalled, 0)
    }

    func testShowNewTabGroupEditor_withPrivateTab_doesNotPresent() async throws {
        let subject = try await createTabGroupEditorSubject(isPrivate: true)

        subject.showNewTabGroupEditor()

        XCTAssertEqual(mockRouter.presentCalled, 0)
        XCTAssertTrue(groupRequests().isEmpty)
    }

    func testShowNewTabGroupEditor_withExistingPresentation_doesNotReplaceIt() async throws {
        let subject = try await createTabGroupEditorSubject()
        let existing = UIViewController()
        browserViewController.viewControllerToPresent = existing

        subject.showNewTabGroupEditor()

        XCTAssertEqual(mockRouter.presentCalled, 0)
        XCTAssertTrue(browserViewController.presentedViewController === existing)
        browserViewController.viewControllerToPresent = nil
        mockRouter.present(existing, animated: false, completion: nil)

        subject.showNewTabGroupEditor()

        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController === existing)
    }

    func testShowNewTabGroupEditor_onCancel_dismissesWithoutCreatingGroup() async throws {
        let subject = try await createTabGroupEditorSubject()
        let selectedTab = tabManager.selectedTab
        subject.showNewTabGroupEditor()
        let host = try XCTUnwrap(mockRouter.presentedViewController as? UIHostingController<TabGroupEditorView>)

        host.rootView.onCancel()

        XCTAssertEqual(mockRouter.dismissCalled, 1)
        XCTAssertTrue(groupRequests().isEmpty)
        XCTAssertTrue(tabManager.selectedTab === selectedTab)
    }

    func testShowNewTabGroupEditor_onSave_requestsAGroupWithANewTab() async throws {
        let subject = try await createTabGroupEditorSubject()
        subject.showNewTabGroupEditor()
        let host = try XCTUnwrap(mockRouter.presentedViewController as? UIHostingController<TabGroupEditorView>)
        let icon = TabGroupIcon.sfSymbol("house.fill")
        let color = try XCTUnwrap(TabGroupColorPalette.options.first {
            $0.id != TabGroupColorPalette.defaultID
        }?.color)

        host.rootView.onSave(" Work ", icon, color)

        XCTAssertEqual(groupRequests(), [.createTabGroup(name: " Work ", icon: icon, color: color, tabIDs: [])])
        XCTAssertEqual(mockRouter.dismissCalled, 1)
    }

    func testShowNewTabGroupEditor_onSave_requestsAGroupWithTheMovingTab() async throws {
        let subject = try await createTabGroupEditorSubject()
        let movedTab = try XCTUnwrap(tabManager.selectedTab)
        subject.showNewTabGroupEditor(movingTabID: movedTab.tabUUID)
        let host = try XCTUnwrap(mockRouter.presentedViewController as? UIHostingController<TabGroupEditorView>)

        host.rootView.onSave("Work", TabGroup.defaultIcon, TabGroupColorPalette.defaultColor)

        XCTAssertEqual(groupRequests(), [.createTabGroup(name: "Work",
                                                         icon: TabGroup.defaultIcon,
                                                         color: TabGroupColorPalette.defaultColor,
                                                         tabIDs: [movedTab.tabUUID])])
        XCTAssertEqual(mockRouter.dismissCalled, 1)
    }

    func testShowNewTabGroupEditor_onSave_requestsAGroupOpeningTheLink() async throws {
        let subject = try await createTabGroupEditorSubject()
        let url = try XCTUnwrap(URL(string: "https://example.com/linked-page"))
        subject.showNewTabGroupEditor(url: url)
        let host = try XCTUnwrap(mockRouter.presentedViewController as? UIHostingController<TabGroupEditorView>)

        host.rootView.onSave("Work", TabGroup.defaultIcon, TabGroupColorPalette.defaultColor)

        XCTAssertEqual(groupRequests(), [.createTabGroup(name: "Work",
                                                         icon: TabGroup.defaultIcon,
                                                         color: TabGroupColorPalette.defaultColor,
                                                         tabIDs: [],
                                                         url: url)])
        XCTAssertEqual(mockRouter.dismissCalled, 1)
    }

    func testShowNewTabGroupEditor_rejectsMissingOrPrivateMovingTab() async throws {
        let subject = try await createTabGroupEditorSubject()
        let movedTab = try XCTUnwrap(tabManager.selectedTab)
        subject.showNewTabGroupEditor(movingTabID: movedTab.tabUUID)
        let host = try XCTUnwrap(mockRouter.presentedViewController as? UIHostingController<TabGroupEditorView>)
        let privateTab = MockTab(profile: profile, isPrivate: true, windowUUID: windowUUID)
        for (index, invalidTab) in [nil, privateTab].enumerated() {
            tabManager.tabsByUUID[movedTab.tabUUID] = invalidTab

            host.rootView.onSave("Work", TabGroup.defaultIcon, TabGroupColorPalette.defaultColor)

            XCTAssertTrue(groupRequests().isEmpty)
            XCTAssertEqual(mockRouter.dismissCalled, index + 1)
        }
    }

    func testShowSettingsWithoutDismissHandler_forwardsToFullRequirement() {
        let handler = MockBrowserCoordinator()

        handler.show(settings: .general)

        XCTAssertEqual(handler.showSettingsCalled, 1)
    }

    func testShowSettings() throws {
        let subject = createSubject()
        subject.show(settings: .general)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? SettingsCoordinator)
        let presentedVC = try XCTUnwrap(mockRouter.presentedViewController as? ThemedNavigationController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(presentedVC.topViewController is AppSettingsTableViewController)
    }

    func testShowLibrary() throws {
        let subject = createSubject()
        subject.show(homepanelSection: .bookmarks)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? LibraryCoordinator)
        let presentedVC = try XCTUnwrap(mockRouter.presentedViewController as? DismissableNavigationViewController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(presentedVC.topViewController is LibraryViewController)
    }

    func testShowEnhancedTrackingProtection() throws {
        let subject = createSubject()
        subject.showEnhancedTrackingProtection(sourceView: UIView())

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? EnhancedTrackingProtectionCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is UINavigationController)
    }

    func testShowTrackerBlockerSheet_presentsTrackerBlockerSheet() {
        let subject = createSubject()
        subject.showTrackerBlockerSheet()

        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is TrackerBlockerSheetViewController)
    }

    func testShowTrackerBlockerSheet_whenAddressBarIsEditing_releasesKeyboard() throws {
        setupStoreWithAddressBar(isEditing: true)
        let subject = createSubject()

        subject.showTrackerBlockerSheet()

        let actions = mockStore.dispatchedModernActions.compactMap { $0 as? ToolbarModernAction }
        XCTAssertEqual(actions.count, 1)
        guard case .didKeyboardRequestChange(let shouldShow) = try XCTUnwrap(actions.first) else {
            XCTFail("Expected a didKeyboardRequestChange action")
            return
        }
        XCTAssertFalse(shouldShow)
    }

    func testShowTrackerBlockerSheet_whenAddressBarIsNotEditing_doesNotReleaseKeyboard() {
        setupStoreWithAddressBar(isEditing: false)
        let subject = createSubject()

        subject.showTrackerBlockerSheet()

        XCTAssertTrue(mockStore.dispatchedModernActions.compactMap { $0 as? ToolbarModernAction }.isEmpty)
    }

    func testShowTrackerBlockerSheet_recordsDashboardViewed() throws {
        typealias ExtraType = GleanMetrics.TrackerBlocker.DashboardViewedExtra
        let subject = createSubject()

        subject.showTrackerBlockerSheet()

        let recorded = glean.savedExtras.compactMap { $0 as? ExtraType }
        let savedExtras = try XCTUnwrap(recorded.first)
        XCTAssertEqual(recorded.count, 1)
        // Nothing has been blocked against the test profile, so the sheet opens empty and unbanded.
        XCTAssertEqual(savedExtras.dashboardState, "empty")
        XCTAssertNil(savedExtras.figures)
    }

    func testStartShareSheetCoordinator_addsShareSheetCoordinator() {
        let subject = createSubject()

        let exp = expectation(description: "present called")
        mockRouter.onPresent = { exp.fulfill() }

        subject.startShareSheetCoordinator(
            shareType: .site(url: URL(string: "https://www.google.com")!),
            shareMessage: ShareMessage(message: "Test Message", subtitle: "Test Subtitle"),
            sourceView: UIView(),
            sourceRect: .zero,
            toastContainer: UIView(),
            popoverArrowDirection: .up
        )

        wait(for: [exp], timeout: 5)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is ShareSheetCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is UIActivityViewController)
    }

    func testStartShareSheetCoordinator_isSharingTabWithTemporaryDocument_upgradesTabShareToFileShare() throws {
        let testWebURL = URL(string: "https://mozilla.org")!
        let testFileURL = URL(string: "file://some/file/url")!
        let testWebpageDisplayTitle = "Mozilla"
        let testShareMessage = ShareMessage(message: "Test Message", subtitle: "Test Subtitle")
        let mockTemporaryDocument = MockTemporaryDocument(withFileURL: testFileURL)
        let testTab = MockShareTab(
            title: testWebpageDisplayTitle,
            url: testWebURL,
            canonicalURL: testWebURL,
            withTemporaryDocument: mockTemporaryDocument
        )

        let mockServerURL = try startMockServer()

        let subject = createSubject()

        subject.startShareSheetCoordinator(
            shareType: .tab(url: mockServerURL, tab: testTab),
            shareMessage: testShareMessage,
            sourceView: UIView(),
            sourceRect: CGRect(),
            toastContainer: UIView(),
            popoverArrowDirection: .up
        )

        let exp = expectation(description: "present called")
        mockRouter.onPresent = { exp.fulfill() }

        wait(for: [exp], timeout: 5.0)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is ShareSheetCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is UIActivityViewController)
        // Right now we have no interface to check the ShareType passed in to ShareSheetCoordinator's start() call, but this
        // can tell us that there was an attempt to download a TemporaryDocument for a tab type share, which is sufficient.
        XCTAssertEqual(mockTemporaryDocument.downloadAsyncCalled, 1)
    }

    // MARK: - shareableFilename

    func testShareableFilename_urlWithExtension_usesLastPathComponent() {
        let url = URL(string: "https://example.com/docs/report.pdf")!

        XCTAssertEqual(BrowserCoordinator.shareableFilename(for: url, mimeType: nil), "report.pdf")
    }

    func testShareableFilename_percentEncodedTraversal_keepsOnlyLastComponent() {
        let url = URL(string: "https://example.com/docs/..%2F..%2Fescaped.pdf")!

        XCTAssertEqual(BrowserCoordinator.shareableFilename(for: url, mimeType: nil), "escaped.pdf")
    }

    func testShareableFilename_traversalWithoutExtension_fallsBackToMimeType() {
        let url = URL(string: "https://example.com/docs/..%2F..")!

        XCTAssertEqual(BrowserCoordinator.shareableFilename(for: url, mimeType: "application/pdf"), "document.pdf")
    }

    func testShareableFilename_noExtensionAndNoMimeType_fallsBackToDocument() {
        let url = URL(string: "https://example.com/docs/view")!

        XCTAssertEqual(BrowserCoordinator.shareableFilename(for: url, mimeType: nil), "document")
    }

    func testShowCreditCardAutofill_addsCredentialAutofillCoordinator() {
        let subject = createSubject()

        subject.showCreditCardAutofill(
            creditCard: nil,
            decryptedCard: nil,
            viewType: .save,
            frame: nil,
            viewController: UIViewController(),
            alertContainer: UIView()
        )

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is CredentialAutofillCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is BottomSheetViewController)
    }

    func testShowSavedLoginAutofill_addsCredentialAutofillCoordinator() {
        let subject = createSubject()
        let testURL = URL(string: "https://example.com")!
        let currentRequestId = "testRequestID"
        let field = FocusFieldType.password
        subject.showSavedLoginAutofill(tabURL: testURL, currentRequestId: currentRequestId, field: field)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is CredentialAutofillCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is BottomSheetViewController)
    }

    func testShowRequiredPassCode_addsCredentialAutofillCoordinator() {
        let subject = createSubject()

        subject.showRequiredPassCode()

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is CredentialAutofillCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        let passcodeViewController = mockRouter.presentedViewController as? DevicePasscodeRequiredViewController
        XCTAssertEqual(passcodeViewController?.shouldUsePrivateOverride, false)
    }

    func testShowQRCode_addsQRCodeCoordinator() {
        let subject = createSubject()
        let delegate = MockQRCodeViewControllerDelegate()
        subject.showQRCode(delegate: delegate)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is QRCodeCoordinator)
    }

    func testShowGoogleLensPhotoPicker_addsPhotoPickerCoordinator() {
        let subject = createSubject()

        subject.showGoogleLensPhotoPicker()

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is PhotoPickerCoordinator)
    }

    func testShowGoogleLensPhotoPicker_calledTwice_addsOnlyOnePhotoPickerCoordinator() {
        let subject = createSubject()

        subject.showGoogleLensPhotoPicker()
        subject.showGoogleLensPhotoPicker()

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is PhotoPickerCoordinator)
    }

    func testShowGoogleLensCamera_whenCameraUnavailable_doesNotPresentOrLeaveChild() {
        // Availability is injected rather than read from the simulator, which reports a camera
        // on a developer machine but not on CI, running the same iOS version.
        var availabilityCalled = false
        let subject = createSubject(isCameraAvailable: {
            availabilityCalled = true
            return false
        })

        subject.showGoogleLensCamera()

        XCTAssertTrue(availabilityCalled)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
        XCTAssertEqual(mockRouter.presentCalled, 0)
    }

    func testShowGoogleLensCamera_whenCameraCoordinatorAlreadyPresent_doesNotAddDuplicate() {
        let subject = createSubject()
        let existing = CameraCoordinator(parentCoordinatorDelegate: subject,
                                         router: mockRouter,
                                         cameraReason: .googleLens) { _ in }
        subject.add(child: existing)

        subject.showGoogleLensCamera()

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is CameraCoordinator)
    }

    // MARK: - VPN alerts

    func testShowVPNFailureAlert_presentsAlertWithActions() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showVPNFailureAlert()

        let alert = try XCTUnwrap(browserViewController.viewControllerToPresent as? UIAlertController)
        XCTAssertEqual(alert.title, .VPN.ErrorBrowsingPopup.Title)
        XCTAssertEqual(alert.message, .VPN.ErrorBrowsingPopup.Body)
        XCTAssertEqual(alert.actions.map(\.title), [
            .VPN.ErrorBrowsingPopup.Continue,
            .VPN.ErrorBrowsingPopup.CloseAllTabs,
            .VPN.ErrorBrowsingPopup.CloseThisTab
        ])
        XCTAssertEqual(alert.actions.first?.style, .destructive)
    }

    func testShowVPNDataLimitAlert_presentsAlertWithDataLimitAndActions() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showVPNDataLimitAlert(dataLimitBytes: 50 * 1024 * 1024 * 1024)

        let alert = try XCTUnwrap(browserViewController.viewControllerToPresent as? UIAlertController)
        XCTAssertEqual(alert.title, .VPN.ReachedDataLimitPopup.Title)
        XCTAssertEqual(alert.message, String(format: .VPN.ReachedDataLimitPopup.Body, "50"))
        XCTAssertEqual(alert.actions.map(\.title), [
            .VPN.ErrorBrowsingPopup.Continue,
            .VPN.ReachedDataLimitPopup.CloseAllTabs,
            .VPN.ReachedDataLimitPopup.CloseThisTab
        ])
        XCTAssertEqual(alert.actions.first?.style, .destructive)
    }

    func testShowVPNLocationUnavailableAlert_presentsAlertWithSingleAction() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showVPNLocationUnavailableAlert()

        let alert = try XCTUnwrap(browserViewController.viewControllerToPresent as? UIAlertController)
        XCTAssertEqual(alert.actions.count, 1)
    }

    func testShowVPNConnectionFailedAlert_presentsAlertWithPreferredCloseAndRetry() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showVPNConnectionFailedAlert()

        let alert = try XCTUnwrap(browserViewController.viewControllerToPresent as? UIAlertController)
        XCTAssertEqual(alert.actions.map(\.style), [.default, .default])
        XCTAssertIdentical(alert.preferredAction, alert.actions.first)
    }

    func testShowVPNLaunchReconnectFailedAlert_presentsAlertWithContinueAndCloseAllTabs() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showVPNLaunchReconnectFailedAlert()

        let alert = try XCTUnwrap(browserViewController.viewControllerToPresent as? UIAlertController)
        XCTAssertEqual(alert.title, .VPN.ErrorBrowsingPopup.Title)
        XCTAssertEqual(alert.message, .VPN.ErrorBrowsingPopup.Body)
        XCTAssertEqual(alert.actions.map(\.title), [
            .VPN.ErrorBrowsingPopup.Continue,
            .VPN.ErrorBrowsingPopup.CloseAllTabs
        ])
        XCTAssertEqual(alert.actions.first?.style, .destructive)
    }

    func testShowVPNAlert_whileVPNAlertStillAlive_doesNotPresentAnother() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showVPNFailureAlert()
        let firstAlert = try XCTUnwrap(browserViewController.viewControllerToPresent as? UIAlertController)
        // Clear the mock so a second alert would be presented on it rather than on `firstAlert`.
        browserViewController.viewControllerToPresent = nil

        withExtendedLifetime(firstAlert) {
            subject.showVPNFailureAlert()
            subject.showVPNDataLimitAlert(dataLimitBytes: 50_000_000_000)
        }

        XCTAssertNil(browserViewController.viewControllerToPresent)
    }

    func testShowVPNAlert_afterPreviousVPNAlertReleased_presentsNewAlert() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        // The alert is autoreleased, so drain the pool to release it with the mock's reference.
        autoreleasepool {
            subject.showVPNFailureAlert()
            browserViewController.viewControllerToPresent = nil
        }

        subject.showVPNDataLimitAlert(dataLimitBytes: 50_000_000_000)

        let alert = browserViewController.viewControllerToPresent as? UIAlertController
        XCTAssertEqual(alert?.title, .VPN.ReachedDataLimitPopup.Title)
    }

    func testSearchGoogleLens_fromToolbarButton_startsSearchTimer() throws {
        let tab = MockTab(profile: profile, windowUUID: windowUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        let subject = createSubject(googleLensService: MockGoogleLensService())

        subject.searchGoogleLens(with: UIImage(), source: .camera)

        let search = try XCTUnwrap(subject.browserViewController.googleLensSearches[tab.tabUUID])
        XCTAssertEqual(glean.startTimingCalled, 1)
        XCTAssertNotNil(search.searchTimerId)
    }

    func testSearchGoogleLens_fromWebImageContextMenu_usesExistingSearchTimer() throws {
        let tab = MockTab(profile: profile, windowUUID: windowUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        let subject = createSubject(googleLensService: MockGoogleLensService())

        subject.searchGoogleLens(with: UIImage(),
                                 source: .contextMenu,
                                 searchTimerId: glean.savedTimerId)

        let search = try XCTUnwrap(subject.browserViewController.googleLensSearches[tab.tabUUID])
        XCTAssertEqual(glean.startTimingCalled, 0)
        XCTAssertNotNil(search.searchTimerId)
    }

    func testSearchGoogleLens_interstitialDisabled_doesNotAddInterstitialCoordinator() {
        featureFlags.enabledFlags = []
        let tab = MockTab(profile: profile, windowUUID: windowUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        let subject = createSubject(googleLensService: MockGoogleLensService())

        subject.searchGoogleLens(with: UIImage(), source: .camera)

        XCTAssertFalse(subject.childCoordinators.contains { $0 is GoogleLensInterstitialCoordinator })
    }

    func testSearchGoogleLens_interstitialEnabled_addsInterstitialCoordinator() {
        featureFlags.enabledFlags = [.googleLensSearchInterstitial]
        let tab = MockTab(profile: profile, windowUUID: windowUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.tabs = [tab]
        tabManager.selectedTab = tab
        let subject = createSubject(googleLensService: MockGoogleLensService())

        subject.searchGoogleLens(with: UIImage(), source: .photoPicker)

        XCTAssertTrue(subject.childCoordinators.contains { $0 is GoogleLensInterstitialCoordinator })
    }

    func testShowQRCode_presentsQRCodeNavigationController() {
        let subject = createSubject()
        let delegate = MockQRCodeViewControllerDelegate()
        subject.showQRCode(delegate: delegate)

        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is QRCodeNavigationController)
    }

    func testShowBackForwardList_presentsBackForwardListViewController() {
        let mockTab = Tab(profile: profile, windowUUID: windowUUID)
        mockTab.url = URL(string: "https://www.google.com")
        mockTab.createWebview(configuration: .init())
        tabManager.selectedTab = mockTab

        let subject = createSubject()
        subject.showBackForwardList()

        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is BackForwardListViewController)
    }

    func testShowTabTray() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        let subject = createSubject()
        subject.showTabTray(selectedPanel: .tabs)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? TabTrayCoordinator)
        let presentedVC = try XCTUnwrap(mockRouter.presentedViewController as? DismissableNavigationViewController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(presentedVC.topViewController is TabTrayViewController)
    }

    func testShowTabTray_withExperiment() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        let exp = expectation(description: "present called")
        mockRouter.onPresent = { exp.fulfill() }

        subject.showTabTray(selectedPanel: .tabs)
        wait(for: [exp], timeout: 5)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? TabTrayCoordinator)
        let presentedVC = try XCTUnwrap(mockRouter.presentedViewController as? DismissableNavigationViewController)
        XCTAssertEqual(mockRouter.presentCalledWithAnimation, 1)
        XCTAssertTrue(presentedVC.topViewController is TabTrayViewController)
    }

    func testShowTabTray_withExperiment_presentsOnNextRunLoopTurn() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        let exp = expectation(description: "present called")
        mockRouter.onPresent = { exp.fulfill() }

        subject.showTabTray(selectedPanel: .tabs)

        // The coordinator and the preloaded tray exist right away, but the presentation is deferred one turn
        // so the heavy UIKit window attach doesn't extend the tap's main-thread turn.
        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertEqual(mockRouter.presentCalledWithAnimation, 0)
        let tray = try XCTUnwrap((subject.childCoordinators[0] as? TabTrayCoordinator)?.tabTrayViewController)
        XCTAssertTrue(tray.isViewLoaded)

        wait(for: [exp], timeout: 5)
        XCTAssertEqual(mockRouter.presentCalledWithAnimation, 1)
    }

    func testShowTabTray_withExperiment_whenSomethingElseGotPresented_removesTabTrayCoordinator() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showTabTray(selectedPanel: .tabs)
        XCTAssertEqual(subject.childCoordinators.count, 1)
        // Simulate another modal being presented before the deferred tab tray presentation runs
        mockRouter.present(UIViewController(), animated: false, completion: nil)

        let exp = expectation(description: "deferred presentation ran")
        DispatchQueue.main.async { exp.fulfill() }
        wait(for: [exp], timeout: 5)

        XCTAssertEqual(mockRouter.presentCalledWithAnimation, 0)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
    }

    func testShowTabTray_withPrivateTabs_withoutExperiment_showDefaultPresentation() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        let subject = createSubject()
        subject.showTabTray(selectedPanel: .privateTabs)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? TabTrayCoordinator)
        let presentedVC = try XCTUnwrap(mockRouter.presentedViewController as? DismissableNavigationViewController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(presentedVC.topViewController is TabTrayViewController)
    }

    func testShowTabTray_withPrivateTabs_withExperiment_showAnimatedPresentation() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        let exp = expectation(description: "present called")
        mockRouter.onPresent = { exp.fulfill() }

        subject.showTabTray(selectedPanel: .privateTabs)
        wait(for: [exp], timeout: 5)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? TabTrayCoordinator)
        let presentedVC = try XCTUnwrap(mockRouter.presentedViewController as? DismissableNavigationViewController)
        XCTAssertEqual(mockRouter.presentCalledWithAnimation, 1)
        XCTAssertTrue(presentedVC.topViewController is TabTrayViewController)
    }

    func testShowTabTray_withSyncedTabs_withoutExperiment_showDefaultPresentation() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showTabTray(selectedPanel: .syncedTabs)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? TabTrayCoordinator)
        let presentedVC = try XCTUnwrap(mockRouter.presentedViewController as? DismissableNavigationViewController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(presentedVC.topViewController is TabTrayViewController)
    }

    func testShowTabTray_withSyncedTabs_withExperiment_showDefaultPresentation() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: true)
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showTabTray(selectedPanel: .syncedTabs)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? TabTrayCoordinator)
        let presentedVC = try XCTUnwrap(mockRouter.presentedViewController as? DismissableNavigationViewController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(presentedVC.topViewController is TabTrayViewController)
    }

    func testDismissTabTray_removesChild() throws {
        let subject = createSubject()
        subject.showTabTray(selectedPanel: .tabs)
        guard let tabTrayCoordinator = subject.childCoordinators[0] as? TabTrayCoordinator else {
            XCTFail("Tab tray coordinator was expected to be resolved")
            return
        }

        subject.didDismissTabTray(from: tabTrayCoordinator)

        XCTAssertEqual(mockRouter.dismissCalled, 1)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
    }

    func testShowPasswordGenerator_presentsPasswordGeneratorBottomSheet() {
        let subject = createSubject()
        let mockTab = Tab(profile: profile, windowUUID: windowUUID)
        let mockEvaluator = MockPasswordGeneratorScriptEvaluator()
        let frameContext = PasswordGeneratorFrameContext(origin: "https://foo.com",
                                                         host: "foo.com",
                                                         scriptEvaluator: mockEvaluator,
                                                         frameInfo: nil)
        subject.showPasswordGenerator(tab: mockTab, frameContext: frameContext)

        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is BottomSheetViewController)
    }

    func testShowContextMenu_addsContextMenuCoordinator() {
        let subject = createSubject()
        let config = ContextMenuConfiguration(site: nil, menuType: nil, sourceView: nil, toastContainer: UIView())
        subject.showContextMenu(for: config)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is ContextMenuCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is PhotonActionSheet)
    }

    func testShowLoadingDocument() {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showDocumentLoading()

        XCTAssertEqual(browserViewController.removeDocumentLoadingViewCalled, 0)
        XCTAssertEqual(browserViewController.showDocumentLoadingViewCalled, 1)
    }

    func testRemoveDocumentLoading() {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.removeDocumentLoading()

        XCTAssertEqual(browserViewController.showDocumentLoadingViewCalled, 0)
        XCTAssertEqual(browserViewController.removeDocumentLoadingViewCalled, 1)
    }

    // MARK: - Summarize Panel

    func testShowSummarizePanel_whenSummarizeFeatureEnabled_showsPanel() async throws {
        // Skip the entire test run if device < iOS 26 due to testing Apple Intelligence capabilities
        guard #available(iOS 26, *) else {
            throw XCTSkip("Skipping iOS 26-only tests on earlier OS versions")
        }
        setIsAppleSummarizerEnabled(true)
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: windowUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.selectedTab = tab
        subject.browserViewController = browserViewController

        subject.showSummarizePanel(.mainMenu, config: SummarizerConfig(instructions: "Test instructions", options: [:]))

        let childCoordinator = subject.childCoordinators.first
        XCTAssertTrue(childCoordinator is SummarizeCoordinator)

        /// Yield the main actor for one run loop, ensuring the animations on the mock BVC's `view.snapshot` can complete.
        /// See PR #31137 for more details.
        await Task.yield()
    }

    func testShowSummarizePanel_whenSelectedTabIsHomePage_doesntShowPanel() throws {
        // Skip the entire test run if device < iOS 26 due to testing Apple Intelligence capabilities
        guard #available(iOS 26, *) else {
            throw XCTSkip("Skipping iOS 26-only tests on earlier OS versions")
        }
        setIsAppleSummarizerEnabled(true)
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: windowUUID, isHomePage: true)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.selectedTab = tab
        subject.browserViewController = browserViewController

        subject.showSummarizePanel(.mainMenu, config: SummarizerConfig(instructions: "Test instructions", options: [:]))

        XCTAssertNil(subject.childCoordinators.first(where: {
            $0 is SummarizeCoordinator
        }))
    }

    func testShowSummarizePanel_whenSummarizeFeatureIsDisabled_doesntShowPanel() {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showSummarizePanel(.mainMenu, config: SummarizerConfig(instructions: "Test instructions", options: [:]))
        XCTAssertNil(subject.childCoordinators.first(where: {
            $0 is SummarizeCoordinator
        }))
    }

    func testShowSummarizePanel_whenSummarizeCoordinatorAlreadyPresent_doesntAddNewOne() async throws {
        // Skip the entire test run if device < iOS 26 due to testing Apple Intelligence capabilities
        guard #available(iOS 26, *) else {
            throw XCTSkip("Skipping iOS 26-only tests on earlier OS versions")
        }
        setIsAppleSummarizerEnabled(true)
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: windowUUID)
        tab.webView = MockTabWebView(tab: tab)
        tabManager.selectedTab = tab
        subject.browserViewController = browserViewController

        // Calling twice showSummarizePanel has to add just once the SummarizeCoordinator.
        subject.showSummarizePanel(.mainMenu, config: SummarizerConfig(instructions: "instructions", options: [:]))
        subject.showSummarizePanel(.mainMenu, config: SummarizerConfig(instructions: "instructions", options: [:]))

        let numberOfSummarizeCoordinators = subject.childCoordinators.count {
            $0 is SummarizeCoordinator
        }
        XCTAssertEqual(numberOfSummarizeCoordinators, 1)

        /// Yield the main actor for one run loop, ensuring the animations on the mock BVC's `view.snapshot` can complete.
        /// See PR #31137 for more details.
        await Task.yield()
    }

    // MARK: - Quick Answers

    func testShowQuickAnswers_addsQuickAnswersCoordinator() {
        let subject = createSubject()

        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is QuickAnswersCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    func testShowQuickAnswers_doesNotAddDuplicateCoordinator() {
        let subject = createSubject()

        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))

        let count = subject.childCoordinators.count { $0 is QuickAnswersCoordinator }
        XCTAssertEqual(count, 1)
    }

    func testShowQuickAnswers_didFinish_removesChild() throws {
        let subject = createSubject()
        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))

        let coordinator = try XCTUnwrap(subject.childCoordinators.first as? QuickAnswersCoordinator)
        subject.didFinish(from: coordinator)

        XCTAssertTrue(subject.childCoordinators.isEmpty)
    }

    func testShowQuickAnswers_withSourceRevealAndNoParkedSession_doesNotHidePill() {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))

        XCTAssertEqual(browserViewController.hideQuickAnswersReturnPillCount, 0)
    }

    func testShowQuickAnswers_withReturnToAnswer_hidesPill() {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showQuickAnswers(transitionType: .returnToAnswer)

        XCTAssertEqual(browserViewController.hideQuickAnswersReturnPillCount, 1)
    }

    func testQuickAnswersOnPark_showsPill() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        let coordinator = try XCTUnwrap(subject.childCoordinators.first as? QuickAnswersCoordinator)
        saveQuickAnswersSession()

        coordinator.parkQuickAnswers(with: .url(URL(string: "https://example.com")!))

        XCTAssertEqual(browserViewController.showQuickAnswersReturnPillCount, 1)
        XCTAssertNotNil(browserViewController.lastReturnPillOnTap)
        XCTAssertNotNil(browserViewController.lastReturnPillOnSwipeAway)
        XCTAssertEqual(mockRouter.dismissCalled, 1)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
    }

    func testReturnPillTap_withoutParkedSession_doesNotPresentQuickAnswers() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        let coordinator = try XCTUnwrap(subject.childCoordinators.first as? QuickAnswersCoordinator)
        coordinator.parkQuickAnswers(with: .url(URL(string: "https://example.com")!))

        browserViewController.lastReturnPillOnTap?(false)

        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
    }

    func testReturnPillSwipe_withoutParkedSession_doesNotHidePill() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        let coordinator = try XCTUnwrap(subject.childCoordinators.first as? QuickAnswersCoordinator)
        coordinator.parkQuickAnswers(with: .url(URL(string: "https://example.com")!))

        browserViewController.lastReturnPillOnSwipeAway?()

        XCTAssertEqual(browserViewController.hideQuickAnswersReturnPillCount, 0)
    }

    func testQuickAnswersOnPark_recordsReturnPillShown() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        let coordinator = try XCTUnwrap(subject.childCoordinators.first as? QuickAnswersCoordinator)
        saveQuickAnswersSession()
        XCTAssertEqual(quickAnswersPillTelemetry.shownCount, 0)

        coordinator.parkQuickAnswers(with: .url(URL(string: "https://example.com")!))

        XCTAssertEqual(quickAnswersPillTelemetry.shownCount, 1)
    }

    func testReturnPillTap_whenMinimized_recordsReturnPillTappedMinimized() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        let coordinator = try XCTUnwrap(subject.childCoordinators.first as? QuickAnswersCoordinator)
        saveQuickAnswersSession()
        coordinator.parkQuickAnswers(with: .url(URL(string: "https://example.com")!))

        browserViewController.lastReturnPillOnTap?(true)

        XCTAssertEqual(quickAnswersPillTelemetry.tappedIsMinimizedValues, [true])
    }

    func testReturnPillTap_whenExpanded_recordsReturnPillTappedNotMinimized() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        let coordinator = try XCTUnwrap(subject.childCoordinators.first as? QuickAnswersCoordinator)
        saveQuickAnswersSession()
        coordinator.parkQuickAnswers(with: .url(URL(string: "https://example.com")!))

        browserViewController.lastReturnPillOnTap?(false)

        XCTAssertEqual(quickAnswersPillTelemetry.tappedIsMinimizedValues, [false])
    }

    func testReturnPillSwipe_withoutParkedSession_doesNotRecordReturnPillDismissed() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))
        let coordinator = try XCTUnwrap(subject.childCoordinators.first as? QuickAnswersCoordinator)
        coordinator.parkQuickAnswers(with: .url(URL(string: "https://example.com")!))

        browserViewController.lastReturnPillOnSwipeAway?()

        XCTAssertTrue(quickAnswersPillTelemetry.dismissedReasons.isEmpty)
    }

    func testShowQuickAnswers_withSourceRevealAndNoParkedSession_doesNotRecordReturnPillDismissed() {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.showQuickAnswers(transitionType: .sourceReveal(sourceRect: .zero))

        XCTAssertTrue(quickAnswersPillTelemetry.dismissedReasons.isEmpty)
    }

    // MARK: - Fox Dash

    func test_showFoxDash_presentsFullScreenFoxDashViewController() throws {
        let subject = createSubject()

        subject.showFoxDash()

        let presented = try XCTUnwrap(mockRouter.presentedViewController as? FoxDashViewController)
        XCTAssertEqual(presented.modalPresentationStyle, .fullScreen)
        XCTAssertEqual(presented.modalTransitionStyle, .crossDissolve)
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    func test_showFoxDash_closeTapped_dismissesRouter() throws {
        let subject = createSubject()
        subject.showFoxDash()
        let presented = try XCTUnwrap(mockRouter.presentedViewController as? FoxDashViewController)
        presented.loadViewIfNeeded()
        let closeButton = try XCTUnwrap(presented.view.subviews.compactMap { $0 as? UIButton }.first)

        closeButton.sendActions(for: .touchUpInside)

        XCTAssertEqual(mockRouter.dismissCalled, 1)
    }

    func test_showFoxDash_recordsHomepageItemTapped() throws {
        typealias ExtraType = GleanMetrics.Homepage.ItemTappedExtra
        let subject = createSubject()

        subject.showFoxDash()

        let recorded = glean.savedExtras.compactMap { $0 as? ExtraType }
        let savedExtras = try XCTUnwrap(recorded.first)
        XCTAssertEqual(recorded.count, 1)
        XCTAssertEqual(savedExtras.section, "header")
        XCTAssertEqual(savedExtras.type, "fox_dash")
    }

    // MARK: - Shortcuts Library

    func testShowShortcutsLibrary_showsShortcutsLibrary() throws {
        let subject = createSubject()

        subject.showShortcutsLibrary()

        XCTAssertNotNil(mockRouter.pushedViewController as? ShortcutsLibraryViewController)
        XCTAssertEqual(mockRouter.pushCalled, 1)
    }

    func testShowPrivacyNoticeLink_showsTermsOfUseLinkView() throws {
        let subject = createSubject()

        guard let url = URL(string: "https://www.mozilla.com") else { return }

        subject.showPrivacyNoticeLink(url: url)

        let navController = mockRouter.presentedViewController as? UINavigationController
        let termsOfUseLinkVC = navController?.viewControllers.first as? TermsOfUseLinkViewController

        XCTAssertNotNil(termsOfUseLinkVC)
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    func testAskedToOpen_pushesSettingsContentViewController() throws {
        let subject = createSubject()
        let navigationController = UINavigationController()
        let mockNavigationController = try XCTUnwrap(mockRouter.navigationController as? MockNavigationController)
        mockNavigationController.presentedViewController = navigationController
        let url = try XCTUnwrap(URL(string: "https://support.mozilla.org"))
        let title = NSAttributedString(string: "Support")

        subject.askedToOpen(url: url, withTitle: title)

        let contentViewController = try XCTUnwrap(
            navigationController.topViewController as? SettingsContentViewController
        )
        XCTAssertEqual(contentViewController.url, url)
        XCTAssertEqual(contentViewController.settingsTitle, title)
        XCTAssertFalse(contentViewController.shouldUsePrivateOverride)
    }

    func testPopToBVC_popsViewControllers() {
        let subject = createSubject()

        mockRouter.push(browserViewController, animated: false)
        (0...1).forEach { _ in
            mockRouter.push(UIViewController(), animated: false)
        }

        subject.popToBVC()

        XCTAssertEqual(mockRouter.popToViewControllerCalled, 1)
    }

    func testShouldShowNewTabToast_returnsTrue() throws {
        let subject = createSubject()

        let tab = Tab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let shouldShowNewTabToast = subject.shouldShowNewTabToast(tab: tab)

        XCTAssertTrue(shouldShowNewTabToast)
    }

    func testShouldShowNewTabToast_returnsFalse() throws {
        let subject = createSubject()

        subject.showShortcutsLibrary()
        let tab = Tab(profile: profile, windowUUID: .XCTestDefaultUUID)
        let shouldShowNewTabToast = subject.shouldShowNewTabToast(tab: tab)

        XCTAssertFalse(shouldShowNewTabToast)
    }

    // MARK: - ParentCoordinatorDelegate

    func testRemoveChildCoordinator_whenDidFinishCalled() {
        let subject = createSubject()
        let childCoordinator = ShareSheetCoordinator(
            router: mockRouter,
            profile: profile,
            tabManager: tabManager)

        subject.add(child: childCoordinator)
        subject.didFinish(from: childCoordinator)

        XCTAssertEqual(subject.childCoordinators.count, 0)
    }

    // MARK: - TabManagerDelegate

    func testDidRemoveTab_removesHomepageTabStateForTab() throws {
        let subject = createSubject()
        let tab = MockTab(profile: profile, windowUUID: windowUUID)
        homepageTabStateStore.updateState(for: tab.tabUUID) { state in
            state.scrollOffsetY = 180
            state.selectedNewsfeedCategoryID = "technology"
            state.newsfeedCategoryPickerOffsetX = 64
        }

        subject.tabManager(tabManager, didRemoveTab: tab, isRestoring: false)

        XCTAssertEqual(homepageTabStateStore.state(for: tab.tabUUID), HomepageTabState())
    }

    func testDidRemoveTab_keepsHomepageTabStateForOtherTabs() throws {
        let subject = createSubject()
        let removedTab = MockTab(profile: profile, windowUUID: windowUUID)
        let otherTab = MockTab(profile: profile, windowUUID: windowUUID)
        homepageTabStateStore.updateState(for: removedTab.tabUUID) { state in
            state.scrollOffsetY = 120
            state.selectedNewsfeedCategoryID = "science"
            state.newsfeedCategoryPickerOffsetX = 40
        }
        homepageTabStateStore.updateState(for: otherTab.tabUUID) { state in
            state.scrollOffsetY = 240
            state.selectedNewsfeedCategoryID = "technology"
            state.newsfeedCategoryPickerOffsetX = 72
        }

        subject.tabManager(tabManager, didRemoveTab: removedTab, isRestoring: false)

        XCTAssertEqual(homepageTabStateStore.state(for: removedTab.tabUUID), HomepageTabState())
        XCTAssertEqual(
            homepageTabStateStore.state(for: otherTab.tabUUID),
            HomepageTabState(
                scrollOffsetY: 240,
                selectedNewsfeedCategoryID: "technology",
                newsfeedCategoryPickerOffsetX: 72
            )
        )
    }

    // MARK: - Search route

    func testHandleSearchQuery_withWidgetSearchOption_passesOptionToBrowser() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(
            subject,
            route: .searchQuery(query: "test query", isPrivate: false, options: [.widgetSearch])
        )

        XCTAssertTrue(result)
        XCTAssertEqual(browserViewController.handleQueryOptions, [.widgetSearch])
    }

    func testHandleSearchQuery_returnsTrue() {
        let query = "test query"
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .searchQuery(query: query, isPrivate: false))

        XCTAssertTrue(result)
        XCTAssertTrue(browserViewController.handleQueryCalled)
        XCTAssertEqual(browserViewController.handleQuery, query)
        XCTAssertEqual(browserViewController.handleQueryCount, 1)
    }

    func testHandleSearch_returnsTrue() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .search(url: URL(string: "https://example.com")!,
                                                                    isPrivate: false,
                                                                    options: nil))

        XCTAssertTrue(result)
        XCTAssertTrue(browserViewController.switchToTabForURLOrOpenCalled)
        XCTAssertEqual(browserViewController.switchToTabForURLOrOpenURL, URL(string: "https://example.com")!)
        XCTAssertEqual(browserViewController.switchToTabForURLOrOpenCount, 1)
    }

    func testHandleSearchWithNormalMode_returnsTrue() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .search(url: URL(string: "https://example.com")!,
                                                                    isPrivate: false))

        XCTAssertTrue(result)
        XCTAssertTrue(browserViewController.switchToTabForURLOrOpenCalled)
        XCTAssertEqual(browserViewController.switchToTabForURLOrOpenURL, URL(string: "https://example.com")!)
        XCTAssertEqual(browserViewController.switchToTabForURLOrOpenCount, 1)
    }

    func testHandleSearchWithNilURL_returnsTrue() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .search(url: nil, isPrivate: false))

        XCTAssertTrue(result)
        XCTAssertFalse(browserViewController.openBlankNewTabCalled)
        XCTAssertFalse(browserViewController.openBlankNewTabIsPrivate)
        XCTAssertEqual(browserViewController.openBlankNewTabCount, 0)
    }

    func testHandleSearchURL_returnsTrue() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(
            subject,
            route: .searchURL(
                url: URL(string: "https://example.com")!,
                tabId: "1234"
            )
        )

        XCTAssertTrue(result)
        XCTAssertTrue(browserViewController.switchToTabForURLOrOpenCalled)
        XCTAssertEqual(browserViewController.switchToTabForURLOrOpenURL, URL(string: "https://example.com")!)
        XCTAssertEqual(browserViewController.switchToTabForURLOrOpenCount, 1)
    }

    func testHandleNilSearchURL_returnsTrue() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .searchURL(url: nil, tabId: "1234"))

        XCTAssertTrue(result)
        XCTAssertTrue(browserViewController.openBlankNewTabCalled)
        XCTAssertFalse(browserViewController.openBlankNewTabIsPrivate)
        XCTAssertEqual(browserViewController.openBlankNewTabCount, 1)
    }

    // MARK: - Homepanel route

    func testHandleHomepanelBookmarks_returnsTrue() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .homepanel(section: .bookmarks))

        XCTAssertTrue(result)
        XCTAssertTrue(browserViewController.showLibraryCalled)
        XCTAssertEqual(browserViewController.showLibraryPanel, .bookmarks)
        XCTAssertEqual(browserViewController.showLibraryCount, 1)
    }

    func testHandleHomepanelHistory_returnsTrue() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .homepanel(section: .history))

        XCTAssertTrue(result)
        XCTAssertTrue(browserViewController.showLibraryCalled)
        XCTAssertEqual(browserViewController.showLibraryPanel, .history)
        XCTAssertEqual(browserViewController.showLibraryCount, 1)
    }

    func testHandleHomepanelReadingList_returnsTrue() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .homepanel(section: .readingList))

        XCTAssertTrue(result)
        XCTAssertTrue(browserViewController.showLibraryCalled)
        XCTAssertEqual(browserViewController.showLibraryPanel, .readingList)
        XCTAssertEqual(browserViewController.showLibraryCount, 1)
    }

    func testHandleHomepanelDownloads_returnsTrue() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .homepanel(section: .downloads))

        XCTAssertTrue(result)
        XCTAssertTrue(browserViewController.showLibraryCalled)
        XCTAssertEqual(browserViewController.showLibraryPanel, .downloads)
        XCTAssertEqual(browserViewController.showLibraryCount, 1)
    }

    func testHandleHomepanelTopSites_returnsTrue() {
        // Given
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        // When
        let result = testCanHandleAndHandle(subject, route: .homepanel(section: .topSites))

        // Then
        XCTAssertTrue(result)
        XCTAssertEqual(browserViewController.openURLInNewTabCount, 1)
        XCTAssertEqual(browserViewController.openURLInNewTabURL, HomePanelType.topSites.internalUrl)
        XCTAssertEqual(browserViewController.openURLInNewTabIsPrivate, false)
    }

    func testHandleNewPrivateTab_returnsTrue() {
        // Given
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        // When
        let result = testCanHandleAndHandle(subject, route: .search(url: nil, isPrivate: true))

        // Then
        XCTAssertTrue(result)
        XCTAssertEqual(browserViewController.openBlankNewTabCount, 0)
        XCTAssertFalse(browserViewController.openBlankNewTabFocusLocationField)
        XCTAssertEqual(browserViewController.openBlankNewTabIsPrivate, false)
    }

    func testHandleHomepanelNewTab_returnsTrue() {
        // Given
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        // When
        let result = testCanHandleAndHandle(subject, route: .search(url: nil, isPrivate: false))

        // Then
        XCTAssertTrue(result)
        XCTAssertEqual(browserViewController.openBlankNewTabCount, 0)
        XCTAssertFalse(browserViewController.openBlankNewTabFocusLocationField)
        XCTAssertEqual(browserViewController.openBlankNewTabIsPrivate, false)
    }

    // MARK: - Default browser route

    func testDefaultBrowser_systemSettings_handlesRoute() {
        let route = Route.defaultBrowser(section: .systemSettings)
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: route)

        XCTAssertTrue(result)
        XCTAssertEqual(applicationHelper.openSettingsCalled, 1)
    }

    func testDefaultBrowser_tutorial_handlesRoute() {
        let route = Route.defaultBrowser(section: .tutorial)
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: route)

        XCTAssertTrue(result)
        XCTAssertNotNil(mockRouter.presentedViewController as? DefaultBrowserOnboardingViewController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? LaunchCoordinator)
    }

    // MARK: - Glean route

    func testGleanRoute_handlesRoute() {
        let expectedURL = URL(string: "www.example.com")!
        let route = Route.glean(url: expectedURL)
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: route)

        XCTAssertTrue(result)
        XCTAssertEqual(glean.handleDeeplinkUrlCalled, 1)
        XCTAssertEqual(glean.savedHandleDeeplinkUrl, expectedURL)
    }

    // MARK: - Settings route

    func testGeneralSettingsRoute_showsGeneralSettingsPage() throws {
        let route = Route.settings(section: .general)
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: route)

        XCTAssertTrue(result)
        let presentedVC = try XCTUnwrap(mockRouter.presentedViewController as? ThemedNavigationController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(presentedVC.topViewController is AppSettingsTableViewController)
    }

    func testShowSettings_whenSheetSurvivingDeepLinksIsPresented_resetsItsAppearance() throws {
        let subject = createSubject()
        let sheet = NativeBottomSheetViewController(windowUUID: windowUUID)
        var didResetAppearance = false
        sheet.onAppearanceReset = { didResetAppearance = true }
        let navigationController = try XCTUnwrap(mockRouter.navigationController as? MockNavigationController)
        navigationController.presentedViewController = sheet

        subject.show(settings: .general)

        XCTAssertTrue(didResetAppearance)
    }

    func testSettingsRoute_whenModalIsPresented_dismissesModalBeforeShowingSettings() throws {
        let subject = createSubject()
        subject.browserHasLoaded()
        let presentedViewController = DismissSpyViewController()
        presentedViewController.onDismiss = {
            XCTAssertEqual(self.mockRouter.presentCalled, 0)
        }
        let navigationController = try XCTUnwrap(
            mockRouter.navigationController as? MockNavigationController
        )
        navigationController.presentedViewController = presentedViewController

        subject.handle(route: .settings(section: .appIcon))

        // Wait for a pending main-thread transition settle before asserting
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))

        XCTAssertEqual(presentedViewController.dismissCalled, 1)
        let presentedNavigationController = try XCTUnwrap(
            mockRouter.presentedViewController as? ThemedNavigationController
        )
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(
            presentedNavigationController.topViewController is UIHostingController<AppIconSelectionView>
        )
        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? SettingsCoordinator)
    }

    func testSettingsRoute_addSettingsCoordinator() {
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .settings(section: .general))

        XCTAssertTrue(result)
        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? SettingsCoordinator)
    }

    func testSettingsRoute_vpnAvailable_presentsVPNSettingsSheet() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("VPN requires iOS 17") }
        featureFlags.enabledFlags = [.vpnFeature]
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .settings(section: .vpn))

        XCTAssertTrue(result)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        let navigationController = mockRouter.presentedViewController as? DismissableNavigationViewController
        XCTAssertTrue(navigationController?.viewControllers.first is VPNSettingsViewController)
    }

    func testSettingsRoute_vpnUnavailable_doesNotShowSettings() {
        featureFlags.enabledFlags = []
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .settings(section: .vpn))

        XCTAssertTrue(result)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
        XCTAssertEqual(mockRouter.presentCalled, 0)
        XCTAssertNil(subject.savedRoute)
    }

    func testSettingsRoute_addSettingsCoordinatorOnlyOnce() {
        let subject = createSubject()
        subject.browserHasLoaded()

        let result1 = testCanHandleAndHandle(subject, route: .settings(section: .general))
        let result2 = testCanHandleAndHandle(subject, route: .settings(section: .general))

        XCTAssertTrue(result1)
        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? SettingsCoordinator)
        XCTAssertFalse(result2)
    }

    func testPresentedCompletion_callsDidFinishSettings_removesChild() {
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .settings(section: .general))
        mockRouter.savedCompletion?()

        XCTAssertTrue(result)
    }

    func testSettingsCoordinatorDelegate_openURLinNewTab() {
        let expectedURL = URL(string: "www.mozilla.com")!
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.openURLinNewTab(expectedURL)

        XCTAssertEqual(browserViewController.openURLInNewTabCount, 1)
        XCTAssertEqual(browserViewController.openURLInNewTabURL, expectedURL)
    }

    func testSettingsCoordinatorDelegate_didFinishSettings_removesChild() {
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .settings(section: .general))
        guard let settingsCoordinator = subject.childCoordinators[0] as? SettingsCoordinator else {
            return XCTFail("settingsCoordinator was not found")
        }
        subject.didFinishSettings(from: settingsCoordinator)

        XCTAssertTrue(result)
        XCTAssertEqual(mockRouter.dismissCalled, 1)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
    }

    func testETPCoordinatorDelegate_settingsOpenPage() {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.settingsOpenPage(settings: .contentBlocker)
        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? SettingsCoordinator)
    }

    func testEnhancedTrackingProtectionCoordinatorDelegate_didFinishETP_removesChild() {
        let subject = createSubject()
        subject.browserHasLoaded()

        subject.showEnhancedTrackingProtection(sourceView: UIView())
        guard let etpCoordinator = subject.childCoordinators[0] as? EnhancedTrackingProtectionCoordinator else {
            return XCTFail("etpCoordinator was not found")
        }
        subject.didFinishEnhancedTrackingProtection(from: etpCoordinator)

        XCTAssertEqual(mockRouter.dismissCalled, 1)
        XCTAssertTrue(subject.childCoordinators.isEmpty)
    }

    // MARK: - WallpaperEngagementCoordinatorDelegate

    func testWallpaperEngagementDidTapCTA_removesChildAndShowsWallpaperSettings() {
        let subject = createSubject()
        let wallpaperCoordinator = WallpaperEngagementCoordinator(
            router: mockRouter,
            windowUUID: windowUUID,
            tabManager: tabManager,
            prefs: profile.prefs
        )
        subject.add(child: wallpaperCoordinator)

        subject.wallpaperEngagementDidTapCTA(from: wallpaperCoordinator)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is SettingsCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    // MARK: - Report broken site

    func testPresentReportBrokenSite_startsTheReportCoordinator() {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.presentReportBrokenSite(url: URL(string: "https://example.com"))

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is WebCompatReportCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    // MARK: - Sign in route

    func testHandleFxaSignIn_returnsTrue() {
        // Given
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        // When
        let params = FxALaunchParams(entrypoint: .fxaDeepLinkNavigation,
                                     query: ["signin": "coolcodes", "user": "foo", "email": "bar"])
        let result = testCanHandleAndHandle(subject, route: .fxaSignIn(params: params))

        // Then
        XCTAssertTrue(result)
        XCTAssertEqual(browserViewController.presentSignInCount, 1)
        XCTAssertEqual(browserViewController.presentSignInFlowType, .emailLoginFlow)
        XCTAssertEqual(browserViewController.presentSignInFxaOptions, params)
        XCTAssertEqual(browserViewController.presentSignInReferringPage, ReferringPage.none)
    }

    func testHandleFxaPairingPresentsPairingFlow() {
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()
        let pairingURL = URL(
            string: "https://accounts.firefox.com/pair#channel_id=channel&channel_key=key&v=2"
        )!

        let result = testCanHandleAndHandle(subject, route: .fxaPairing(url: pairingURL))

        XCTAssertTrue(result)
        XCTAssertEqual(browserViewController.presentPairingCount, 1)
        XCTAssertEqual(browserViewController.presentPairingURL, pairingURL)
    }

    // MARK: - App action route

    func testHandleClosePrivateTabs_returnsTrue() {
        // Given
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        // When
        let result = testCanHandleAndHandle(subject, route: .action(action: .closePrivateTabs))

        // Then
        XCTAssertTrue(result)
        guard let windowManager = (AppContainer.shared.resolve() as WindowManager) as? MockWindowManager else {
            return XCTFail("windowManager was not found")
        }
        XCTAssertEqual(windowManager.closePrivateTabsMultiActionCalled, 1)
    }

    func testHandleShowOnboarding_returnsTrueAndShowsOnboarding() {
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = testCanHandleAndHandle(subject, route: .action(action: .showIntroOnboarding))

        XCTAssertTrue(result)
        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertNotNil(subject.childCoordinators[0] as? LaunchCoordinator)
    }

    // MARK: - Saved route

    func testSavesRoute_whenLaunchFinished() throws {
        let subject = createSubject()
        subject.findAndHandle(route: .defaultBrowser(section: .tutorial))
        subject.start(with: nil)

        subject.didFinishLaunch(
            from: LaunchCoordinator(
                router: mockRouter,
                windowUUID: .XCTestDefaultUUID
            )
        )

        XCTAssertNotNil(subject.savedRoute)
    }

    func testSavedRouteCalled_whenBrowserHasLoaded() throws {
        let subject = createSubject()
        subject.findAndHandle(route: .defaultBrowser(section: .tutorial))
        subject.start(with: nil)

        subject.browserHasLoaded()

        XCTAssertNotNil(mockRouter.presentedViewController as? DefaultBrowserOnboardingViewController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    func testSavesRoute_whenBrowserNotLoaded() {
        let subject = createSubject()

        let coordinator = subject.findAndHandle(route: .defaultBrowser(section: .tutorial))

        XCTAssertNotNil(subject.savedRoute)
        XCTAssertNil(coordinator)
    }

    func testSavesRoute_whenTabManagerIsRestoring() {
        tabManager.isRestoringTabs = true
        let subject = createSubject()
        subject.browserHasLoaded()

        let coordinator = subject.findAndHandle(route: .defaultBrowser(section: .tutorial))

        XCTAssertNotNil(subject.savedRoute)
        XCTAssertNil(coordinator)
    }

    func testSavedRouteCalled_whenRestoredTabsIsCalled() async {
        tabManager.isRestoringTabs = true
        let subject = createSubject()
        subject.browserHasLoaded()
        subject.findAndHandle(route: .defaultBrowser(section: .tutorial))
        let exp = expectation(description: "Saved route handled")
        mockRouter.onPresent = { exp.fulfill() }

        subject.tabManagerDidRestoreTabs(tabManager)
        XCTAssertNil(mockRouter.presentedViewController)

        tabManager.isRestoringTabs = false
        await fulfillment(of: [exp], timeout: 1)

        XCTAssertNotNil(mockRouter.presentedViewController as? DefaultBrowserOnboardingViewController)
        XCTAssertEqual(mockRouter.presentCalled, 1)
    }

    // MARK: - Library

    func testOneLibraryCoordinatorInstanceExists_whenPresetingMultipleLibraryTabs() {
        let subject = createSubject()

        // When the coordinator is created, there should no instance of LibraryCoordinator
        XCTAssertFalse(subject.childCoordinators.contains { $0 is LibraryCoordinator })

        // We show the library with bookmarks tab
        subject.show(homepanelSection: .bookmarks)

        // Checking to see if there's one library coordinator instance presented
        XCTAssertEqual(subject.childCoordinators.filter { $0 is LibraryCoordinator }.count, 1)

        // We try to show the library again on downloads tab (notice for now the Done
        // button is not connected and will not remove the coordinator). Showing the
        // library again should use the existing instance of the LibraryCoordinator
        subject.show(homepanelSection: .downloads)

        // Checking to see if there's only one library coordinator instance presented
        XCTAssertEqual(subject.childCoordinators.filter { $0 is LibraryCoordinator }.count, 1)
    }

    func testTappingOpenUrl_CallsTheDidSelectUrlOnBrowserViewController() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        // We show the library with bookmarks tab
        subject.show(homepanelSection: .bookmarks)

        let coordinator = try XCTUnwrap(
            subject.childCoordinators.first { $0 is LibraryCoordinator } as? LibraryCoordinator)
        let url = URL(string: "http://google.com")!
        coordinator.libraryPanel(didSelectURL: url, visitType: .bookmark)

        XCTAssertTrue(browserViewController.didSelectURLCalled)
        XCTAssertEqual(browserViewController.lastOpenedURL, url)
        XCTAssertEqual(browserViewController.lastVisitType, .bookmark)
    }

    func testTappingOpenUrlInNewTab_CallsTheDidSelectUrlInNewTapOnBrowserViewController() throws {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        // We show the library with bookmarks tab
        subject.show(homepanelSection: .bookmarks)

        let coordinator = try XCTUnwrap(
            subject.childCoordinators.first { $0 is LibraryCoordinator } as? LibraryCoordinator)
        let url = URL(string: "http://google.com")!
        coordinator.libraryPanelDidRequestToOpenInNewTab(url, isPrivate: true)

        XCTAssertTrue(browserViewController.didRequestToOpenInNewTabCalled)
        XCTAssertEqual(browserViewController.lastOpenedURL, url)
        XCTAssertTrue(browserViewController.isPrivate)
    }

    func testOpenRecentlyClosedSiteInNewTab_addsOneTabToTabManager() {
        let subject = createSubject()

        subject.openRecentlyClosedSiteInNewTab(URL(string: "https://www.google.com")!, isPrivate: false)

        XCTAssertEqual(tabManager.lastSelectedTabs.count, 1)
    }

    func testShowAddressAutofill_addsAddressAutofillCoordinator() {
        // Arrange
        let subject = createSubject()

        // Act
        subject.showAddressAutofill(frame: nil)
        // Assert
        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is AddressAutofillCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is BottomSheetViewController)
    }

    // MARK: - Menu
    func testShowMainMenu_addsMainMenuCoordinator() {
        let subject = createSubject()
        XCTAssertTrue(subject.childCoordinators.isEmpty)

        subject.showMainMenu()

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is MainMenuCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController?.children.first is MainMenuViewController)
    }

    func testMainMenuCoordinatorDelegate_didDidDismiss_removesChild() {
        let subject = createSubject()
        subject.browserHasLoaded()

        subject.showMainMenu()
        guard let menuCoordinator = subject.childCoordinators[0] as? MainMenuCoordinator else {
            XCTFail("Main menu coordinator was expected to be resolved")
            return
        }

        menuCoordinator.dismissMenuModal(animated: false)

        XCTAssertTrue(subject.childCoordinators.isEmpty)
    }

    // MARK: - Search Engine Selection
    func testShowSearchEngineSelection_addsSearchEngineSelectionCoordinator() {
        let subject = createSubject()
        XCTAssertTrue(subject.childCoordinators.isEmpty)

        subject.showSearchEngineSelection(forSourceView: UIView())

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is SearchEngineSelectionCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is DismissableNavigationViewController)
        XCTAssertTrue(mockRouter.presentedViewController?.children.first is SearchEngineSelectionViewController)
    }

    func testSearchEngineSelectionCoordinatorDelegate_navigatesToSettings() {
        let subject = createSubject()
        subject.browserHasLoaded()

        subject.showSearchEngineSelection(forSourceView: UIView())
        guard let searchEngineSelectionCoordinator = subject.childCoordinators[0] as? SearchEngineSelectionCoordinator else {
            XCTFail("Search engine selection coordinator was expected to be resolved")
            return
        }

        searchEngineSelectionCoordinator.navigateToSearchSettings(animated: false)

        XCTAssertTrue(subject.childCoordinators[0] is SettingsCoordinator)
        XCTAssertTrue(mockRouter.presentedViewController?.children.first is AppSettingsTableViewController)
    }

    // MARK: - Microsurvey
    func testShowMicrosurvey_addsMicrosurveyCoordinator() {
        let subject = createSubject()

        subject.showMicrosurvey(model: MicrosurveyMock.model)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is MicrosurveyCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is DismissableNavigationViewController)
        XCTAssertTrue(mockRouter.presentedViewController?.children.first is MicrosurveyViewController)
    }

    // MARK: - Edit Bookmark Controller
    func testShowEditBookmarks_addBookmarksCoordinator() {
        let subject = createSubject()

        let folder = MockFxBookmarkNode(type: .folder,
                                        guid: "0",
                                        position: 0,
                                        isRoot: false,
                                        title: "TestFolder")
        let bookmark = MockFxBookmarkNode(type: .bookmark,
                                          guid: "1",
                                          position: 0,
                                          isRoot: false,
                                          title: "TestBookmark")

        subject.showEditBookmark(parentFolder: folder, bookmark: bookmark)

        XCTAssertEqual(subject.childCoordinators.count, 1)
        XCTAssertTrue(subject.childCoordinators.first is BookmarksCoordinator)
        XCTAssertEqual(mockRouter.presentCalled, 1)
        XCTAssertTrue(mockRouter.presentedViewController is DismissableNavigationViewController)
        XCTAssertTrue(mockRouter.presentedViewController?.children.first is EditBookmarkViewController)
        let editBookmarkViewController = mockRouter.presentedViewController?.children.first as? EditBookmarkViewController
        XCTAssertEqual(editBookmarkViewController?.shouldUsePrivateOverride, false)
    }

    func testShowEditBookmarks_didDidDismiss_removesChild() {
        let subject = createSubject()

        let folder = MockFxBookmarkNode(type: .folder,
                                        guid: "0",
                                        position: 0,
                                        isRoot: false,
                                        title: "TestFolder")
        let bookmark = MockFxBookmarkNode(type: .bookmark,
                                          guid: "1",
                                          position: 0,
                                          isRoot: false,
                                          title: "TestBookmark")

        subject.showEditBookmark(parentFolder: folder, bookmark: bookmark)
        guard let bookmarksCoordinator = subject.childCoordinators[0] as? BookmarksCoordinator else {
            XCTFail("Bookmarks coordinator was expected to be resolved")
            return
        }

        subject.didFinish(from: bookmarksCoordinator)

        XCTAssertTrue(subject.childCoordinators.isEmpty)
    }

    // MARK: - WindowEventCoordinator
    func testWindowWillClose_matchingUUID_removesContentAndDetachesBrowserViewController() {
        let subject = createSubject()
        let bvc = subject.browserViewController
        let parent = UIViewController()
        parent.addChild(bvc)
        bvc.didMove(toParent: parent)

        let homepage = HomepageViewController(windowUUID: windowUUID,
                                              tabManager: tabManager,
                                              overlayManager: overlayModeManager,
                                              toastContainer: UIView())
        bvc.contentContainer.add(content: homepage)
        bvc.header.addArrangedSubview(UIView())
        bvc.overKeyboardContainer.addArrangedSubview(UIView())
        bvc.bottomContainer.addArrangedSubview(UIView())

        subject.coordinatorHandleWindowEvent(event: .windowWillClose, uuid: windowUUID)

        XCTAssertNil(bvc.contentContainer.contentController)
        XCTAssertNil(homepage.view.superview)
        XCTAssertFalse(bvc.contentContainer.hasAnyHomepage)
        XCTAssertTrue(bvc.header.arrangedSubviews.isEmpty)
        XCTAssertTrue(bvc.overKeyboardContainer.arrangedSubviews.isEmpty)
        XCTAssertTrue(bvc.bottomContainer.arrangedSubviews.isEmpty)
        XCTAssertNil(bvc.parent)
        XCTAssertTrue(parent.children.isEmpty)
    }

    func testWindowWillClose_matchingUUID_removesWebViewContent() {
        let subject = createSubject()
        let bvc = subject.browserViewController
        let webview = WebviewViewController(webView: WKWebView())
        bvc.contentContainer.add(content: webview)
        XCTAssertTrue(bvc.contentContainer.hasWebView)

        subject.coordinatorHandleWindowEvent(event: .windowWillClose, uuid: windowUUID)

        XCTAssertNil(bvc.contentContainer.contentController)
        XCTAssertNil(webview.view.superview)
        XCTAssertFalse(bvc.contentContainer.hasWebView)
    }

    func testWindowWillClose_matchingUUID_releasesEmbeddedContent() {
        let subject = createSubject()
        let bvc = subject.browserViewController
        weak var weakWebview: WebviewViewController?

        autoreleasepool {
            let webview = WebviewViewController(webView: WKWebView())
            weakWebview = webview
            bvc.contentContainer.add(content: webview)

            subject.coordinatorHandleWindowEvent(event: .windowWillClose, uuid: windowUUID)
        }

        XCTAssertNil(weakWebview, "Embedded content should be freed once the window closes.")
    }

    func testWindowWillClose_differentUUID_doesNotReleaseBrowserViewController() {
        let subject = createSubject()
        let bvc = subject.browserViewController
        let parent = UIViewController()
        parent.addChild(bvc)
        bvc.didMove(toParent: parent)

        let webview = WebviewViewController(webView: WKWebView())
        bvc.contentContainer.add(content: webview)
        bvc.header.addArrangedSubview(UIView())
        bvc.overKeyboardContainer.addArrangedSubview(UIView())
        bvc.bottomContainer.addArrangedSubview(UIView())

        subject.coordinatorHandleWindowEvent(event: .windowWillClose, uuid: UUID())

        XCTAssertTrue(bvc.contentContainer.contentController === webview)
        XCTAssertNotNil(webview.view.superview)
        XCTAssertTrue(bvc.contentContainer.hasWebView)
        XCTAssertEqual(bvc.header.arrangedSubviews.count, 1)
        XCTAssertEqual(bvc.overKeyboardContainer.arrangedSubviews.count, 1)
        XCTAssertEqual(bvc.bottomContainer.arrangedSubviews.count, 1)
        XCTAssertTrue(bvc.parent === parent)
    }

    // MARK: - Child coordinator lifetime

    func testShowTabTray_tabTrayCoordinatorIsReleasedWithParent() throws {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        let subject = createSubject()

        subject.showTabTray(selectedPanel: .tabs)

        let child = try XCTUnwrap(subject.childCoordinators[TabTrayCoordinator.self])
        trackForMemoryLeaks(child)
    }

    func testShowEditBookmarks_bookmarksCoordinatorIsReleasedWithParent() throws {
        let subject = createSubject()
        let folder = MockFxBookmarkNode(type: .folder,
                                        guid: "0",
                                        position: 0,
                                        isRoot: false,
                                        title: "TestFolder")
        let bookmark = MockFxBookmarkNode(type: .bookmark,
                                          guid: "1",
                                          position: 0,
                                          isRoot: false,
                                          title: "TestBookmark")

        subject.showEditBookmark(parentFolder: folder, bookmark: bookmark)

        let child = try XCTUnwrap(subject.childCoordinators[BookmarksCoordinator.self])
        trackForMemoryLeaks(child)
    }

    func testSettingsRoute_settingsCoordinatorIsReleasedWithParent() throws {
        let subject = createSubject()
        subject.browserHasLoaded()

        subject.handle(route: .settings(section: .general))

        let child = try XCTUnwrap(subject.childCoordinators[SettingsCoordinator.self])
        trackForMemoryLeaks(child)
    }

    func testShowMicrosurvey_microsurveyCoordinatorIsReleasedWithParent() throws {
        let subject = createSubject()

        subject.showMicrosurvey(model: MicrosurveyMock.model)

        let child = try XCTUnwrap(subject.childCoordinators[MicrosurveyCoordinator.self])
        trackForMemoryLeaks(child)
    }

    // MARK: - Route handling

    // MARK: canHandle(route:)

    func testCanHandle_returnsFalse_beforeBrowserLoaded() {
        let subject = createSubject()

        let result = subject.canHandle(route: .search(url: nil, isPrivate: false))

        XCTAssertFalse(result)
    }

    func testCanHandle_returnsFalse_whenTabsAreRestoring() {
        tabManager.isRestoringTabs = true
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = subject.canHandle(route: .search(url: nil, isPrivate: false))

        XCTAssertFalse(result, "isRestoringTabs should block route handling (FXIOS-13351)")
    }

    func testCanHandle_returnsTrue_whenBrowserReadyAndNotRestoring() {
        tabManager.isRestoringTabs = false
        let subject = createSubject()
        subject.browserHasLoaded()

        let result = subject.canHandle(route: .search(url: nil, isPrivate: false))

        XCTAssertTrue(result)
    }

    // MARK: handle(route:)

    func testHandle_doesNotExecuteRoute_beforeBrowserLoaded() {
        let subject = createSubject()
        subject.browserViewController = browserViewController

        subject.handle(route: .searchQuery(query: "firefox", isPrivate: false))

        XCTAssertFalse(browserViewController.handleQueryCalled)
    }

    func testHandle_doesNotExecuteRoute_whenTabsAreRestoring() {
        tabManager.isRestoringTabs = true
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        subject.handle(route: .searchQuery(query: "firefox", isPrivate: false))

        XCTAssertFalse(browserViewController.handleQueryCalled,
                       "Route should not execute while tabs are restoring (FXIOS-13351)")
    }

    func testHandle_executesRoute_whenBrowserReadyAndNotRestoring() {
        tabManager.isRestoringTabs = false
        let subject = createSubject()
        subject.browserViewController = browserViewController
        subject.browserHasLoaded()

        subject.handle(route: .searchQuery(query: "firefox", isPrivate: false))

        XCTAssertTrue(browserViewController.handleQueryCalled)
        XCTAssertEqual(browserViewController.handleQuery, "firefox")
    }

    // MARK: - StoreTestUtility
    func setupAppState() -> AppState {
        return AppState()
    }

    private func setupStoreWithAddressBar(isEditing: Bool) {
        var toolbarState = ToolbarState(windowUUID: windowUUID)
        toolbarState.addressToolbar = toolbarState.addressToolbar
            .copy(isEditing: isEditing)
            .copy(shouldShowKeyboard: isEditing)

        mockStore = MockStoreForMiddleware(state: AppState(
            presentedComponents: PresentedComponentsState(
                components: [
                    .browserViewController(BrowserViewControllerState(windowUUID: windowUUID)),
                    .toolbar(toolbarState)
                ]
            )
        ))
        StoreTestUtilityHelper.setupStore(with: mockStore)
    }

    // MARK: - Helpers
    private func createTabGroupEditorSubject(isPrivate: Bool = false,
                                             file: StaticString = #filePath,
                                             line: UInt = #line) async throws -> BrowserCoordinator {
        featureFlags.enabledFlags.insert(.tabGroups)
        let groups = TabGroupManager()
        groups.load([])
        tabManager.tabGroupManager = groups
        let tab = MockTab(profile: profile, isPrivate: isPrivate, windowUUID: windowUUID)
        tabManager.tabs = [tab]
        tabManager.normalTabs = isPrivate ? [] : [tab]
        tabManager.privateTabs = isPrivate ? [tab] : []
        tabManager.tabsByUUID[tab.tabUUID] = tab
        tabManager.selectedTab = tab
        trackForMemoryLeaks(groups, file: file, line: line)
        addTeardownBlock { @MainActor [weak tabManager, weak featureFlags, weak mockRouter] in
            mockRouter?.presentedViewController = nil
            tabManager?.tabGroupManager = nil
            featureFlags?.enabledFlags.remove(.tabGroups)
        }
        let subject = createSubject(file: file, line: line)
        subject.browserViewController = browserViewController
        return subject
    }

    private func groupRequests() -> [TabGroupsAction] {
        mockStore.dispatchedModernActions.compactMap { $0 as? TabGroupsAction }
    }

    private func createSubject(googleLensService: GoogleLensServicing = GoogleLensService(),
                               isCameraAvailable: @escaping @MainActor () -> Bool = { true },
                               eventQueue: EventQueue<AppEvent> = AppEventQueue,
                               file: StaticString = #filePath,
                               line: UInt = #line) -> BrowserCoordinator {
        let subject = BrowserCoordinator(router: mockRouter,
                                         screenshotService: screenshotService,
                                         tabManager: tabManager,
                                         homepageTabStateStore: homepageTabStateStore,
                                         profile: profile,
                                         glean: glean,
                                         applicationHelper: applicationHelper,
                                         googleLensService: googleLensService,
                                         quickAnswersSessionStorage: quickAnswersSessionStorage,
                                         quickAnswersPillTelemetry: quickAnswersPillTelemetry,
                                         wallpaperManager: wallpaperManager,
                                         eventQueue: eventQueue,
                                         isCameraAvailable: isCameraAvailable)
        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }

    private func showHomepage(on subject: BrowserCoordinator) {
        subject.showHomepage(
            overlayManager: overlayModeManager,
            isZeroSearch: false,
            statusBarScrollDelegate: scrollDelegate,
            toastContainer: UIView()
        )
    }

    private func waitForNextRunLoop() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    private func enableWallpaperEngagement() {
        featureFlags.enabledFlags.insert(.wallpaperEngagementSheet)
        setWallpaperMarketingSlug(wallpaperMarketingSlug)
    }

    private func enableVPNOnboarding() {
        featureFlags.enabledFlags.formUnion([.vpnFeature, .vpnOnboardingSheet])
    }

    private func setWallpaperMarketingSlug(_ slug: String) {
        FxNimbus.shared.features.wallpaperEngagementSheetFeature.with(initializer: { _ in
            WallpaperEngagementSheetFeature(enabled: true, marketingSlug: slug)
        })
    }

    private func saveQuickAnswersSession() {
        quickAnswersSessionStorage.latestSession = QuickAnswersSessionSnapshot(
            question: "Question",
            result: .empty(),
            conversation: DefaultQuickAnswersConversation()
        )
    }

    private func testCanHandleAndHandle(_ subject: Coordinator, route: Route) -> Bool {
        let result = subject.canHandle(route: route)
        subject.handle(route: route)
        return result
    }

    private func setIsDeeplinkOptimizationRefactorEnabled(_ enabled: Bool) {
        FxNimbus.shared.features.deeplinkOptimizationRefactorFeature.with { _ in
            return DeeplinkOptimizationRefactorFeature(enabled: enabled)
        }
    }

    private func setIsAppleSummarizerEnabled(_ isEnabled: Bool) {
        // Apple summarizer doesn't run on an experiment, it relies only on user defaults.
        // See `AppleIntelligenceUtil`
        UserDefaults.standard.set(isEnabled, forKey: PrefsKeys.appleIntelligenceAvailable)
    }

    private func setIsAppAttestEnabled(_ isEnabled: Bool) {
        FxNimbus.shared.features.summarizerAppAttestAuthFeature.with { _ in
            return SummarizerAppAttestAuthFeature(enabled: true)
        }
    }

    private func setupNimbusTabTrayUIExperimentTesting(isEnabled: Bool) {
        if isEnabled {
            featureFlags.enabledFlags.insert(.tabTrayUIExperiments)
        } else {
            featureFlags.enabledFlags.remove(.tabTrayUIExperiments)
        }
        FxNimbus.shared.features.tabTrayUiExperiments.with { _ in
            return TabTrayUiExperiments(
                enabled: isEnabled
            )
        }
    }

    // MARK: - Mock Server

    func startMockServer() throws -> URL {
        let webServer = GCDWebServer()

        webServer.addHandler(forMethod: "GET",
                             path: "/",
                             request: GCDWebServerRequest.self) { (request) -> GCDWebServerResponse? in
            return GCDWebServerDataResponse()
        }

        if !webServer.start(withPort: 0, bonjourName: nil) {
            XCTFail("Can't start the GCDWebServer")
        }

        return URL(string: "http://localhost:\(webServer.port)")!
    }
}

private struct MockGoogleLensService: GoogleLensServicing {
    func makeUploadRequest(for image: UIImage,
                           viewportSize: CGSize,
                           entryPoint: GoogleLensUploadEntryPoint) -> URLRequest? {
        return URLRequest(url: URL(string: "https://lens.google.com/upload")!)
    }
}

private final class DismissSpyViewController: UIViewController {
    var dismissCalled = 0
    var onDismiss: (() -> Void)?

    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        dismissCalled += 1
        onDismiss?()
        completion?()
    }
}

private final class MockQuickAnswersReturnPillTelemetry: QuickAnswersReturnPillTelemetry {
    private(set) var shownCount = 0
    private(set) var tappedIsMinimizedValues = [Bool]()
    private(set) var dismissedReasons = [QuickAnswersReturnPillDismissReason]()

    func returnPillShown() {
        shownCount += 1
    }

    func returnPillTapped(isMinimized: Bool) {
        tappedIsMinimizedValues.append(isMinimized)
    }

    func returnPillDismissed(reason: QuickAnswersReturnPillDismissReason) {
        dismissedReasons.append(reason)
    }
}
