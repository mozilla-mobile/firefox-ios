// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import MozillaAppServices
import Storage
import TestKit
import XCTest

@testable import Client

class LoginBottomSheetViewModelTests: XCTestCase {
    @MainActor
    func testInitialization() {
        let viewModel = LoginBottomSheetViewModel(
            tabURL: URL(string: "https://example.com")!,
            field: FocusFieldType.password,
            loginStorage: MockLoginStorage(),
            logger: MockLogger(),
            onLoginCellTap: { _ in },
            manageLoginInfoAction: { }
        )

        XCTAssertNotNil(viewModel)
        XCTAssertTrue(viewModel.logins.isEmpty)
    }

    @MainActor
    func testFetchLoginsSuccess() async {
        let mockLoginStorage = MockLoginStorage()

        let viewModel = LoginBottomSheetViewModel(
            tabURL: URL(string: "https://test.com")!,
            field: FocusFieldType.password,
            loginStorage: mockLoginStorage,
            logger: MockLogger(),
            onLoginCellTap: { _ in },
            manageLoginInfoAction: { }
        )

        await viewModel.fetchLogins()

        XCTAssertEqual(viewModel.logins.count, 2)
    }

    @MainActor
    func testFetchLoginsFailure() async {
        let mockLoginStorage = MockLoginStorage()
        // Configure mock to throw an error
        mockLoginStorage.shouldThrowError = true

        let mockLogger = MockLogger()

        let viewModel = LoginBottomSheetViewModel(
            tabURL: URL(string: "https://example.com")!,
            field: FocusFieldType.password,
            loginStorage: mockLoginStorage,
            logger: mockLogger,
            onLoginCellTap: { _ in },
            manageLoginInfoAction: { }
        )

        await viewModel.fetchLogins()

        XCTAssertNotNil(mockLogger.savedMessage)
        XCTAssertEqual(mockLogger.savedLevel, .warning)
        XCTAssertEqual(mockLogger.savedCategory, .autofill)
    }

    @MainActor
    func testOnLoginCellTap() {
        var didTapLogin = false

        let viewModel = LoginBottomSheetViewModel(
            tabURL: URL(string: "https://example.com")!,
            field: FocusFieldType.password,
            loginStorage: MockLoginStorage(),
            logger: MockLogger(),
            onLoginCellTap: { _ in didTapLogin = true },
            manageLoginInfoAction: { }
        )

        // Simulate tapping a login cell
        viewModel.onLoginCellTap(Login(
            credentials: URLCredential(
                user: "test",
                password: "doubletest",
                persistence: .permanent
            ),
            protectionSpace: URLProtectionSpace.fromOrigin("https://test.com")
        ))

        XCTAssertTrue(didTapLogin)
    }

    @MainActor
    func testManageLoginInfoAction() {
        var didTapManageInfo = false

        let viewModel = LoginBottomSheetViewModel(
            tabURL: URL(string: "https://example.com")!,
            field: FocusFieldType.password,
            loginStorage: MockLoginStorage(),
            logger: MockLogger(),
            onLoginCellTap: { _ in },
            manageLoginInfoAction: { didTapManageInfo = true }
        )

        // Simulate tapping manage login info
        viewModel.manageLoginInfoAction()

        XCTAssertTrue(didTapManageInfo)
    }

    @MainActor
    func testListItems_forPasswordField_showsHostAndUsername_andTapCallsOnLoginCellTap() throws {
        var tappedLogin: Login?
        let viewModel = createListSubject(onLoginCellTap: { tappedLogin = $0 })
        let login = makeLogin(username: "test")
        viewModel.logins = [login]

        let item = try XCTUnwrap(viewModel.listItems.first)
        item.action?()

        XCTAssertEqual(viewModel.listItems.count, 1)
        XCTAssertEqual(item.icon, .favicon(siteURLString: login.origin))
        XCTAssertEqual(item.title, "example.com")
        XCTAssertEqual(item.description, "test")
        XCTAssertEqual(item.a11yIdentifier, "loginCell_0")
        XCTAssertEqual(tappedLogin?.username, "test")
    }

    @MainActor
    func testListItems_forUsernameField_showsUsernameAndMaskedPassword() throws {
        let viewModel = createListSubject(field: .username)
        viewModel.logins = [makeLogin(username: "test")]

        let item = try XCTUnwrap(viewModel.listItems.first)

        XCTAssertEqual(item.title, "test")
        XCTAssertEqual(item.description, String(repeating: "•", count: 13))
    }

    @MainActor
    func testListItems_withEmptyUsername_showsNoUsernamePlaceholder() throws {
        let viewModel = createListSubject()
        viewModel.logins = [makeLogin(username: "")]

        let item = try XCTUnwrap(viewModel.listItems.first)

        XCTAssertEqual(item.description, .PasswordAutofill.LoginListCellNoUsername)
    }

    @MainActor
    func testFooterItems_isManagePasswordsLink() throws {
        var didTapManageInfo = false
        let viewModel = createListSubject(manageLoginInfoAction: { didTapManageInfo = true })

        guard case let .link(title, _, action) = try XCTUnwrap(viewModel.footerItems.first) else {
            return XCTFail("Expected a link")
        }
        action()

        XCTAssertEqual(viewModel.footerItems.count, 1)
        XCTAssertEqual(title, .PasswordAutofill.ManagePasswordsButton)
        XCTAssertTrue(didTapManageInfo)
    }

    @MainActor
    private func createListSubject(field: FocusFieldType = .password,
                                   onLoginCellTap: @escaping (Login) -> Void = { _ in },
                                   manageLoginInfoAction: @escaping () -> Void = {}) -> LoginBottomSheetViewModel {
        LoginBottomSheetViewModel(
            tabURL: URL(string: "https://example.com")!,
            field: field,
            loginStorage: MockLoginStorage(),
            logger: MockLogger(),
            onLoginCellTap: onLoginCellTap,
            manageLoginInfoAction: manageLoginInfoAction
        )
    }

    private func makeLogin(username: String) -> Login {
        Login(
            credentials: URLCredential(user: username, password: "doubletest", persistence: .permanent),
            protectionSpace: URLProtectionSpace.fromOrigin("https://example.com")
        )
    }
}
