// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

typealias GleanMetrics = [String: [String: GleanJSONValue]]

/// Metric types as they're keyed in a ping's `metrics` section.
enum GleanMetricType: String {
    case boolean
    case counter
    case datetime
    case quantity
    case string
    case uuid
    case url
    case labeledCounter = "labeled_counter"
}

/// Any JSON value from a ping payload.
enum GleanJSONValue: Decodable, Sendable, Equatable, CustomStringConvertible {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([GleanJSONValue])
    case object([String: GleanJSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([GleanJSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: GleanJSONValue].self))
        }
    }

    var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    /// The value as an integer, if it's a whole number.
    var integerValue: Int64? {
        guard case .number(let value) = self, value == value.rounded() else { return nil }
        return Int64(exactly: value)
    }

    var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var description: String {
        switch self {
        case .null: return "null"
        case .bool(let value): return "\(value)"
        case .number(let value): return "\(value)"
        case .string(let value): return "\"\(value)\""
        case .array(let values): return "\(values)"
        case .object(let values): return "\(values)"
        }
    }
}
