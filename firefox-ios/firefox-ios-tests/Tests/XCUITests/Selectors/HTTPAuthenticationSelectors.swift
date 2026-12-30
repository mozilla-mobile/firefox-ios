// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

protocol HTTPAuthenticationSelectorsSet {
    var ALERT: Selector { get }
    var ALERT_TITLE: Selector { get }
    var USERNAME_FIELD: Selector { get }
    var PASSWORD_FIELD: Selector { get }
    var CANCEL_BUTTON: Selector { get }
    var LOG_IN_BUTTON: Selector { get }
    var AUTHENTICATED_RESPONSE: Selector { get }
    var all: [Selector] { get }
    func realmMessage(host: String, realm: String) -> Selector
}

struct HTTPAuthenticationSelectors: HTTPAuthenticationSelectorsSet {
    private enum IDs {
        static let alertTitle = String.AuthenticatorPromptTitle
        static let cancelButton = String.AuthenticatorCancel
        static let logInButton = String.AuthenticatorLogin
        static let authenticatedResponse = "\"authenticated\": true"
    }

    let ALERT = Selector.alertByTitle(
        IDs.alertTitle,
        description: "HTTP authentication alert",
        groups: ["alert", "authentication"]
    )

    let ALERT_TITLE = Selector.staticTextByExactLabel(
        IDs.alertTitle,
        description: "Title of the HTTP authentication alert",
        groups: ["alert", "authentication"]
    )

    var USERNAME_FIELD: Selector {
        Selector.textField(
            in: ALERT,
            description: "Username field in the HTTP authentication alert",
            groups: ["alert", "authentication"]
        )
    }

    var PASSWORD_FIELD: Selector {
        Selector.element(
            .secureTextField,
            in: ALERT,
            value: "secureTextField",
            description: "Password field in the HTTP authentication alert",
            groups: ["alert", "authentication"]
        )
    }

    var CANCEL_BUTTON: Selector {
        Selector.buttonByLabel(
            IDs.cancelButton,
            in: ALERT,
            description: "Cancel button in the HTTP authentication alert",
            groups: ["alert", "authentication"]
        )
    }

    var LOG_IN_BUTTON: Selector {
        Selector.buttonByLabel(
            IDs.logInButton,
            in: ALERT,
            description: "Log in button in the HTTP authentication alert",
            groups: ["alert", "authentication"]
        )
    }

    let AUTHENTICATED_RESPONSE = Selector.staticTextLabelContains(
        IDs.authenticatedResponse,
        description: "Successful authentication response on the web page",
        groups: ["authentication"]
    )

    var all: [Selector] {
        [ALERT, ALERT_TITLE, USERNAME_FIELD, PASSWORD_FIELD, CANCEL_BUTTON, LOG_IN_BUTTON, AUTHENTICATED_RESPONSE]
    }

    func realmMessage(host: String, realm: String) -> Selector {
        Selector.staticTextByExactLabel(
            String(format: String.AuthenticatorPromptRealmMessage, host, realm),
            description: "Message of the HTTP authentication alert for \(host)",
            groups: ["alert", "authentication"]
        )
    }
}
