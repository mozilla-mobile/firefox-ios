// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation

import struct MozillaAppServices.Login

@MainActor
final class LoginBottomSheetViewModel: ObservableObject {
    @Published var logins: [Login] = []

    private let tabURL: URL
    private let field: FocusFieldType
    private let loginStorage: LoginStorage
    private let logger: Logger
    let onLoginCellTap: (Login) -> Void
    let manageLoginInfoAction: () -> Void

    init(
        tabURL: URL,
        field: FocusFieldType,
        loginStorage: LoginStorage,
        logger: Logger,
        onLoginCellTap: @escaping (Login) -> Void,
        manageLoginInfoAction: @escaping () -> Void
    ) {
        self.tabURL = tabURL
        self.field = field
        self.loginStorage = loginStorage
        self.logger = logger
        self.onLoginCellTap = onLoginCellTap
        self.manageLoginInfoAction = manageLoginInfoAction
    }

    private var isFillingPassword: Bool {
        field == .password
    }

    func fetchLogins() async {
        do {
            let logins = try await loginStorage.listLogins()
            self.logins = logins.filter { login in
                if field == FocusFieldType.username && login.username.isEmpty { return false }
                guard let recordHostnameURL = URL(string: login.hostname) else { return false }
                return recordHostnameURL.baseDomain == tabURL.baseDomain
            }
            self.logins.sort {
                guard let login0 = URL(string: $0.hostname) else {
                    return false
                }
                guard let login1 = URL(string: $1.hostname) else {
                    return false
                }
                return login0.host == tabURL.host && login1.host != tabURL.host
            }
        } catch {
            self.logger.log("Error fetching logins",
                            level: .warning,
                            category: .autofill,
                            description: "Error fetching logins: \(error.localizedDescription)")
        }
    }
}

extension LoginBottomSheetViewModel: AutofillBottomSheetModel {
    /// Has a fixed length, to not reveal how long the password is.
    private static let maskedPassword = String(repeating: "•", count: 13)

    var listItems: [AutofillListItem] {
        logins.enumerated().map { index, login in
            let username = login.username.isEmpty ? String.PasswordAutofill.LoginListCellNoUsername : login.username
            let host = URL(string: login.origin)?.normalizedHost ?? login.origin
            return AutofillListItem(
                icon: .favicon(siteURLString: login.origin),
                title: isFillingPassword ? host : username,
                description: isFillingPassword ? username : Self.maskedPassword,
                a11yLabel: AttributedString("\(host), \(username)"),
                a11yIdentifier: "loginCell_\(index)",
                action: { [onLoginCellTap] in onLoginCellTap(login) }
            )
        }
    }

    var footerItems: [AutofillBottomSheetFooterItem] {
        [.link(title: .PasswordAutofill.ManagePasswordsButton, action: manageLoginInfoAction)]
    }

    func load() async {
        await fetchLogins()
    }
}
