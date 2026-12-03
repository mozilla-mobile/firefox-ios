// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// A Glean ping uploaded by the app and captured by `GleanPingServer`.
struct GleanPing: Sendable {
    private struct Payload: Decodable {
        let events: [GleanEvent]?
        let metrics: GleanMetrics?
    }

    /// Ping name taken from the upload path `/submit/<app>/<name>/<version>/<id>`, e.g. `events`.
    let name: GleanPingName
    let events: [GleanEvent]
    /// Organized by type, then by name (e.g. `metrics["quantity"]?["installation.install_counter"]`)
    let metrics: GleanMetrics
    /// The full ping payload, as uploaded by the app.
    let json: Data

    init(path: String, body: Data) throws {
        let components = path.split(separator: "/")
        guard components.count >= 5, components[0] == "submit" else {
            throw GleanPingParseError.unexpectedPath
        }

        let pingNameString = String(components[2])
        guard let pingName = GleanPingName(rawValue: pingNameString) else {
            throw GleanPingParseError.unrecognizedPing(pingNameString)
        }

        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: body)
        } catch {
            throw GleanPingParseError.invalidJSON(String(describing: error))
        }

        self.name = pingName
        self.events = payload.events ?? []
        self.metrics = payload.metrics ?? [:]
        self.json = body
    }

    /// `json` indented with sorted keys, for test report attachments.
    var prettyJSON: Data {
        guard let object = try? JSONSerialization.jsonObject(with: json),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        else { return json }
        return pretty
    }

    /// The value of the `type` metric with the `category.name` id,
    /// e.g. `metric(.quantity, "installation.install_counter")`.
    func metric(_ type: GleanMetricType, _ id: String) -> GleanJSONValue? {
        metrics[type.rawValue]?[id]
    }

    // MARK: Helpers for parsing metric types

    func quantity(_ id: String) -> Int64? {
        metric(.quantity, id)?.integerValue
    }

    func counter(_ id: String) -> Int64? {
        metric(.counter, id)?.integerValue
    }

    func boolean(_ id: String) -> Bool? {
        metric(.boolean, id)?.boolValue
    }

    func string(_ id: String) -> String? {
        metric(.string, id)?.stringValue
    }

    /// Parses a `datetime` metric recorded with a `time_unit` of `second` or finer, e.g. `2026-12-03T14:01:15-06:00`.
    func datetime(_ id: String) -> Date? {
        guard let value = metric(.datetime, id)?.stringValue else { return nil }

        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) {
            return date
        } else {
            formatter.formatOptions.insert(.withFractionalSeconds)
            return formatter.date(from: value)
        }
    }
}

enum GleanPingParseError: Error, CustomStringConvertible {
    case unexpectedPath
    case invalidJSON(String)
    case unrecognizedPing(String)

    var description: String {
        switch self {
        case .unexpectedPath:
            return "path isn't /submit/<app>/<ping>/<version>/<id>"
        case .invalidJSON(let detail):
            return "invalid ping JSON: \(detail)"
        case .unrecognizedPing(let detail):
            return "unrecognized ping name: \(detail)"
        }
    }
}
