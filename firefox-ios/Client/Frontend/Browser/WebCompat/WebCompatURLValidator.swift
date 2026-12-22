// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Foundation
import WebEngine

enum WebCompatURLValidator {
    /// `URLFormatter` alone can accept hosts like `.com`, so hosts carrying an empty or
    /// whitespaced label are turned down too.
    static func isReportable(_ text: String, urlFormatter: URLFormatter = DefaultURLFormatter()) -> Bool {
        guard let url = urlFormatter.getURL(entry: text),
              url.isWebPage(includeDataURIs: false),
              let host = url.host
        else { return false }
        return host.split(separator: ".", omittingEmptySubsequences: false)
            .allSatisfy { !$0.isEmpty && !$0.contains(where: \.isWhitespace) }
    }
}
