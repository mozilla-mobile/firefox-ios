// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

struct GleanEvent: Decodable, Sendable, CustomStringConvertible {
    let category: String
    let name: String
    let extra: [String: String]?

    var description: String {
        "\(category).\(name) \(extra ?? [:])"
    }

    /// Whether this is `category.name` and its extras contain every key/value in `extras`.
    func matches(category: String, name: String, extras: [String: String]) -> Bool {
        guard self.category == category, self.name == name else { return false }
        return extras.allSatisfy { extra?[$0.key] == $0.value }
    }
}
