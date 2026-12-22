// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// Parses `Content-Disposition` response header
/// RFC 6266: https://www.rfc-editor.org/info/rfc6266/
public enum ContentDisposition {
    /// Returns true if the header's disposition type is `attachment`. The type is matched case-insensitively,
    /// ignoring whitespace and parameters.
    public static func isAttachment(_ headerValue: String?) -> Bool {
        guard let headerValue else { return false }
        let dispositionType = headerValue
            .split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false)
            .first ?? ""
        return dispositionType.trimmingCharacters(in: .whitespaces).lowercased() == "attachment"
    }

    /// Whether `response` has a `Content-Disposition` header with the `attachment` disposition type.
    public static func isAttachment(_ response: URLResponse?) -> Bool {
        let headerValue = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")
        return isAttachment(headerValue)
    }
}
