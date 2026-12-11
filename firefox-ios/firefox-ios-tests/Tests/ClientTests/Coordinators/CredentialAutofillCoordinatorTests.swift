// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

@testable import ComponentLibrary
import Common
import Glean
import MozillaAppServices
import XCTest

@testable import Client

@MainActor
final class CredentialAutofillCoordinatorTests: XCTestCase {
    private var profile: MockProfile!
    private var router: MockRouter!
    private var parentCoordinator: MockBrowserCoordinator!
    private var tabManager: MockTabManager!
    private var creditCardProvider: MockCreditCardProvider!

    override func setUp() async throws {
        try await super.setUp()
        profile = makeProfile()
        tabManager = MockTabManager()
        router = MockRouter(navigationController: MockNavigationController())
        parentCoordinator = MockBrowserCoordinator()
        creditCardProvider = MockCreditCardProvider()
        DependencyHelperMock().bootstrapDependencies(injectedProfile: profile, injectedTabManager: tabManager)
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        // Presenting saved-login sheet can leave a SwiftUI render pending, which queries
        // ThemeManager in AppContainer. Keep a ThemeManager registered after reset so a
        // deferred render can never fatal-error against an empty container. This registered
        // dependency gets cleared for other test suites any time we bootstrapDependencies.
        AppContainer.shared.register(service: MockThemeManager() as ThemeManager)
        AppContainer.shared.bootstrap()
        profile = nil
        router = nil
        parentCoordinator = nil
        tabManager = nil
        creditCardProvider = nil
        try await super.tearDown()
    }

    func testShowCreditCardAutofill_withSaveState_presentsImmediatelyWithoutPrefetchingCards() {
        let subject = createSubject()

        subject.showCreditCardAutofill(
            creditCard: nil,
            decryptedCard: nil,
            viewType: .save,
            frame: nil,
            viewController: UIViewController(),
            alertContainer: UIView()
        )

        XCTAssertEqual(creditCardProvider.listCreditCardsCalledCount, 0)
        XCTAssertEqual(router.presentCalled, 1)
        let bottomSheet = (router.presentedViewController as? UINavigationController)?.viewControllers.first
            as? AutofillBottomSheetViewController
        XCTAssertNotNil(bottomSheet)
        XCTAssertEqual(bottomSheet?.navigationItem.leftBarButtonItem?.accessibilityIdentifier,
                       AccessibilityIdentifiers.Autofill.creditCardCloseButton)
        XCTAssertEqual(router.presentedAnimated, true)
    }

    func testShowCreditCardAutofill_withUpdateState_presentsFixedSheetWithoutGrabber() throws {
        let subject = createSubject()

        subject.showCreditCardAutofill(
            creditCard: nil,
            decryptedCard: nil,
            viewType: .update,
            frame: nil,
            viewController: UIViewController(),
            alertContainer: UIView()
        )

        let navigationController = try XCTUnwrap(router.presentedViewController as? UINavigationController)
        let bottomSheet = try XCTUnwrap(navigationController.viewControllers.first as? AutofillBottomSheetViewController)
        let sheet = try XCTUnwrap(navigationController.sheetPresentationController)
        XCTAssertFalse(bottomSheet.isResizable)
        XCTAssertFalse(sheet.prefersGrabberVisible)
        XCTAssertEqual(sheet.detents.count, 1)
    }

    func testShowCreditCardAutofill_withSaveState_presentsResizableSheetWithoutLargeDetentUntilContentOverflows() throws {
        let subject = createSubject()

        subject.showCreditCardAutofill(
            creditCard: nil,
            decryptedCard: nil,
            viewType: .save,
            frame: nil,
            viewController: UIViewController(),
            alertContainer: UIView()
        )

        let navigationController = try XCTUnwrap(router.presentedViewController as? UINavigationController)
        let bottomSheet = try XCTUnwrap(navigationController.viewControllers.first as? AutofillBottomSheetViewController)
        let sheet = try XCTUnwrap(navigationController.sheetPresentationController)
        XCTAssertTrue(bottomSheet.isResizable)
        if #available(iOS 16.0, *) {
            XCTAssertFalse(sheet.prefersGrabberVisible)
            XCTAssertFalse(sheet.detents.contains { $0.identifier == .large })
        } else {
            XCTAssertTrue(sheet.prefersGrabberVisible)
        }
    }

    func testShowCreditCardAutofill_withSelectSavedCard_prefetchesCardsBeforePresenting() {
        let subject = createSubject()
        creditCardProvider.shouldDeferListCreditCardsCompletion = true
        let presentExpectation = expectation(description: "wait for bottom sheet to present")
        router.onPresent = {
            presentExpectation.fulfill()
        }

        subject.showCreditCardAutofill(
            creditCard: nil,
            decryptedCard: nil,
            viewType: .selectSavedCard,
            frame: nil,
            viewController: UIViewController(),
            alertContainer: UIView()
        )

        XCTAssertEqual(creditCardProvider.listCreditCardsCalledCount, 1)
        XCTAssertEqual(router.presentCalled, 0)

        creditCardProvider.deferredListCreditCardsCompletion?([creditCardProvider.exampleCreditCard], nil)

        wait(for: [presentExpectation], timeout: 1.0)
        XCTAssertEqual(router.presentCalled, 1)
        XCTAssertTrue((router.presentedViewController as? UINavigationController)?.viewControllers.first
            is AutofillBottomSheetViewController)
        XCTAssertEqual(router.presentedAnimated, false)
    }

    func testShowCreditCardAutofill_withSelectSavedCardAndNoCards_finishesWithoutPresenting() {
        let subject = createSubject()
        creditCardProvider.creditCards = []
        let prefetchExpectation = expectation(description: "wait for card prefetch")

        subject.showCreditCardAutofill(
            creditCard: nil,
            decryptedCard: nil,
            viewType: .selectSavedCard,
            frame: nil,
            viewController: UIViewController(),
            alertContainer: UIView()
        )
        DispatchQueue.main.async {
            prefetchExpectation.fulfill()
        }

        wait(for: [prefetchExpectation], timeout: 1.0)
        XCTAssertEqual(creditCardProvider.listCreditCardsCalledCount, 1)
        XCTAssertEqual(router.presentCalled, 0)
        XCTAssertEqual(parentCoordinator.didFinishCalled, 1)
    }

    func testSavedLoginSelection_whenSelectedTabOriginMatches_fillsCredential() throws {
        Self.setupTelemetry(with: profile)
        defer { self.tearDownLoginAutofillTelemetry() }
        tabManager.selectedTab = makeTab(urlString: "https://httpbin.org/login")
        let subject = createSubject()

        try selectSavedLogin(
            on: subject,
            capturedTabURL: URL(string: "https://httpbin.org")!,
            login: makeLogin(origin: "https://httpbin.org")
        )

        XCTAssertNotNil(GleanMetrics.Logins.autofilled.testGetValue(),
                        "Same-origin selection should inject the credential")
    }

    func testSavedLoginSelection_whenSelectedTabNavigatedToOtherOrigin_doesNotFill() throws {
        Self.setupTelemetry(with: profile)
        defer { self.tearDownLoginAutofillTelemetry() }
        // Sheet opened for httpbin.org, but the named tab was navigated to pie.dev while open.
        tabManager.selectedTab = makeTab(urlString: "https://pie.dev/target")
        let subject = createSubject()

        try selectSavedLogin(
            on: subject,
            capturedTabURL: URL(string: "https://httpbin.org")!,
            login: makeLogin(origin: "https://httpbin.org")
        )

        XCTAssertNil(GleanMetrics.Logins.autofilled.testGetValue(),
                     "Cross-origin selection should not inject the credential")
    }

    func testSavedLoginSelection_whenSelectedTabSameHostDifferentScheme_doesNotFill() throws {
        Self.setupTelemetry(with: profile)
        defer { self.tearDownLoginAutofillTelemetry() }
        tabManager.selectedTab = makeTab(urlString: "http://httpbin.org/login")
        let subject = createSubject()

        try selectSavedLogin(
            on: subject,
            capturedTabURL: URL(string: "https://httpbin.org")!,
            login: makeLogin(origin: "https://httpbin.org")
        )

        XCTAssertNil(GleanMetrics.Logins.autofilled.testGetValue(),
                     "http/https origin mismatch should not inject the credential")
    }

    private func selectSavedLogin(
        on subject: CredentialAutofillCoordinator,
        capturedTabURL: URL,
        login: MozillaAppServices.Login
    ) throws {
        subject.showSavedLoginAutofill(tabURL: capturedTabURL, currentRequestId: "req-1", field: .username)
        let navigationController = try XCTUnwrap(router.presentedViewController as? UINavigationController)
        let bottomSheet = try XCTUnwrap(navigationController.viewControllers.first as? AutofillBottomSheetViewController)
        let hostingController = try XCTUnwrap(
            bottomSheet.child as? SelfSizingHostingController<AutofillSheetView<LoginListViewModel>>
        )
        hostingController.rootView.model.onLoginCellTap(login)
    }

    private func tearDownLoginAutofillTelemetry() {
        Self.tearDownTelemetry()
        // tearDownTelemetry() resets AppContainer. Presenting the saved-login sheet schedules a
        // SwiftUI render that resolves ThemeManager from AppContainer during teardown, so
        // re-register one immediately to keep that render code from failing.
        AppContainer.shared.register(service: MockThemeManager() as ThemeManager)
        AppContainer.shared.bootstrap()
    }

    private func makeTab(urlString: String) -> Tab {
        let tab = Tab(profile: profile, windowUUID: .XCTestDefaultUUID)
        tab.url = URL(string: urlString)
        return tab
    }

    private func makeLogin(origin: String) -> MozillaAppServices.Login {
        return MozillaAppServices.Login(
            id: "test-id",
            timesUsed: 1,
            timeCreated: 0,
            timeLastUsed: 0,
            timePasswordChanged: 0,
            timeLastBreachAlertDismissed: nil,
            origin: origin,
            httpRealm: nil,
            formActionOrigin: nil,
            usernameField: "",
            passwordField: "",
            password: "test",
            username: "test"
        )
    }

    private func createSubject() -> CredentialAutofillCoordinator {
        let subject = CredentialAutofillCoordinator(
            profile: profile,
            router: router,
            parentCoordinator: parentCoordinator,
            creditCardProvider: creditCardProvider,
            tabManager: tabManager
        )
        trackForMemoryLeaks(subject)
        return subject
    }
}
