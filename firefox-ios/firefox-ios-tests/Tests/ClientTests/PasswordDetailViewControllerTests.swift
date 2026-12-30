// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Storage
import Shared
import XCTest

@testable import Client

@MainActor
final class PasswordDetailViewControllerTests: XCTestCase {
    private var viewModel: PasswordDetailViewControllerModel!

    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        let login = LoginRecord(
            credentials: URLCredential(user: "user", password: "password", persistence: .none),
            protectionSpace: URLProtectionSpace.fromOrigin("https://example.com")
        )
        viewModel = PasswordDetailViewControllerModel(profile: makeProfile(), login: login, breachRecord: nil)
    }

    override func tearDown() async throws {
        viewModel = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testEditMenu_forTappedRow_usesTheRowFromTheIdentifier() throws {
        let subject = createSubject()
        let passwordIndexPath = try XCTUnwrap(viewModel.indexPath(for: .password))
        let configuration = UIEditMenuConfiguration(identifier: passwordIndexPath as NSIndexPath, sourcePoint: .zero)

        let menu = menu(for: configuration, in: subject)

        XCTAssertEqual(menu?.children.map(\.title), [.MenuHelperReveal, .MenuHelperCopy])
    }

    func testEditMenu_forSecondaryClick_usesTheRowAtTheSourcePoint() throws {
        let subject = createSubject()
        let passwordIndexPath = try XCTUnwrap(viewModel.indexPath(for: .password))
        let usernameIndexPath = try XCTUnwrap(viewModel.indexPath(for: .username))
        _ = menu(for: UIEditMenuConfiguration(identifier: passwordIndexPath as NSIndexPath, sourcePoint: .zero),
                 in: subject)
        let usernameRow = try XCTUnwrap(tableView(in: subject)).rectForRow(at: usernameIndexPath)
        let configuration = UIEditMenuConfiguration(identifier: nil,
                                                    sourcePoint: CGPoint(x: usernameRow.midX, y: usernameRow.midY))

        let menu = menu(for: configuration, in: subject)

        XCTAssertEqual(menu?.children.map(\.title), [.MenuHelperCopy])
    }

    func testEditMenu_forSecondaryClickOnRowWithoutMenu_returnsNil() throws {
        let subject = createSubject()
        let deleteIndexPath = try XCTUnwrap(viewModel.indexPath(for: .delete))
        let deleteRow = try XCTUnwrap(tableView(in: subject)).rectForRow(at: deleteIndexPath)
        let configuration = UIEditMenuConfiguration(identifier: nil,
                                                    sourcePoint: CGPoint(x: deleteRow.midX, y: deleteRow.midY))

        XCTAssertNil(menu(for: configuration, in: subject))
    }

    private func menu(for configuration: UIEditMenuConfiguration,
                      in subject: PasswordDetailViewController) -> UIMenu? {
        return subject.editMenuInteraction(UIEditMenuInteraction(delegate: nil),
                                           menuFor: configuration,
                                           suggestedActions: [])
    }

    private func tableView(in subject: PasswordDetailViewController) -> UITableView? {
        return subject.view.subviews.first { $0 is UITableView } as? UITableView
    }

    private func createSubject() -> PasswordDetailViewController {
        let subject = PasswordDetailViewController(viewModel: viewModel,
                                                   windowUUID: .XCTestDefaultUUID,
                                                   themeManager: MockThemeManager())
        subject.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        subject.view.layoutIfNeeded()
        trackForMemoryLeaks(subject)
        return subject
    }
}
