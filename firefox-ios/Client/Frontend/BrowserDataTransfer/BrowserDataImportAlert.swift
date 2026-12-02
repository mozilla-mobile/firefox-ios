// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import UIKit
import WebDataTransfer

@MainActor
enum BrowserDataImportAlert {
    /// Used when the source browser is not known, such as for an invalid import request.
    static let fallbackSourceBrowserName = "Browser"

    static func make(for result: BrowserTransferResult) -> UIAlertController {
        let sourceBrowserName = result.sourceBrowserName ?? fallbackSourceBrowserName
        switch result.outcome {
        case .success:
            return makeSuccess(sourceBrowserName: sourceBrowserName)
        case .failure:
            return makeFailure(sourceBrowserName: sourceBrowserName)
        }
    }

    static func makeSuccess(sourceBrowserName: String) -> UIAlertController {
        typealias Strings = String.BrowserDataTransfer.ImportSuccess
        let alert = UIAlertController(
            title: String(format: Strings.Title, sourceBrowserName),
            message: String(format: Strings.Message, AppName.shortName.rawValue),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: Strings.GotItButton, style: .default))
        return alert
    }

    static func makeFailure(sourceBrowserName: String = fallbackSourceBrowserName) -> UIAlertController {
        typealias Strings = String.BrowserDataTransfer.ImportFailure
        let alert = UIAlertController(
            title: String(format: Strings.Title, sourceBrowserName),
            message: Strings.Message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: Strings.DismissButton, style: .default))
        return alert
    }
}
