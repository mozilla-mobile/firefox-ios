// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import MozillaAppServices
import XCTest

@testable import Client

@MainActor
final class AddressAutofillCoordinatorTests: XCTestCase {
    private var profile: MockProfile!
    private var router: MockRouter!
    private var parentCoordinator: MockBrowserCoordinator!
    private var tabManager: MockTabManager!

    override func setUp() async throws {
        try await super.setUp()
        profile = makeProfile()
        tabManager = MockTabManager()
        router = MockRouter(navigationController: MockNavigationController())
        parentCoordinator = MockBrowserCoordinator()
        DependencyHelperMock().bootstrapDependencies(injectedProfile: profile, injectedTabManager: tabManager)
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        AppContainer.shared.register(service: MockThemeManager() as ThemeManager)
        AppContainer.shared.bootstrap()
        profile = nil
        router = nil
        parentCoordinator = nil
        tabManager = nil
        try await super.tearDown()
    }

    func testShowAddressAutofill_presentsAutofillBottomSheet() {
        let subject = createSubject()

        subject.showAddressAutofill(frame: nil)

        XCTAssertEqual(router.presentCalled, 1)
        let navigationController = router.presentedViewController as? UINavigationController
        let bottomSheet = navigationController?.viewControllers.first as? AutofillBottomSheetViewController
        XCTAssertEqual(bottomSheet?.title, .Addresses.Settings.UseSavedAddressFromKeyboard)
    }

    func testAddressSelection_dismissesBottomSheet() throws {
        let subject = createSubject()
        subject.showAddressAutofill(frame: nil)
        let navigationController = try XCTUnwrap(router.presentedViewController as? UINavigationController)
        let bottomSheet = try XCTUnwrap(navigationController.viewControllers.first as? AutofillBottomSheetViewController)
        let hostingController = try XCTUnwrap(
            bottomSheet.child as? AutofillBottomSheetHostingController<AddressListViewModel>
        )

        hostingController.rootView.model.handleAddressSelection(makeAddress())

        XCTAssertEqual(router.dismissCalled, 1)
        XCTAssertEqual(parentCoordinator.didFinishCalled, 1)
    }

    func testCloseButton_dismissesBottomSheet() throws {
        let subject = createSubject()
        subject.showAddressAutofill(frame: nil)
        let navigationController = try XCTUnwrap(router.presentedViewController as? UINavigationController)
        let bottomSheet = try XCTUnwrap(navigationController.viewControllers.first as? AutofillBottomSheetViewController)
        let closeButton = try XCTUnwrap(bottomSheet.navigationItem.leftBarButtonItem)

        bottomSheet.close()

        XCTAssertEqual(closeButton.accessibilityIdentifier, AccessibilityIdentifiers.Autofill.addressCloseButton)
        XCTAssertEqual(closeButton.accessibilityLabel, .CloseButtonTitle)
        XCTAssertEqual(router.dismissCalled, 1)
    }

    private func makeAddress() -> Address {
        Address(
            guid: "12345-ABCDE",
            name: "Jane Doe",
            organization: "",
            streetAddress: "Hauptstrasse 1",
            addressLevel3: "",
            addressLevel2: "Berlin",
            addressLevel1: "",
            postalCode: "10115",
            country: "DE",
            tel: "",
            email: "",
            timeCreated: 0,
            timeLastUsed: nil,
            timeLastModified: 0,
            timesUsed: 0
        )
    }

    private func createSubject() -> AddressAutofillCoordinator {
        let subject = AddressAutofillCoordinator(
            profile: profile,
            router: router,
            parentCoordinator: parentCoordinator,
            tabManager: tabManager
        )
        trackForMemoryLeaks(subject)
        return subject
    }
}
