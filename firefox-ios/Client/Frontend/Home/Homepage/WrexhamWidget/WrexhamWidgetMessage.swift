// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// A message from the widget, as defined by protocol v1 in mozilla/framed-widgets `docs/host-integration.md`.
/// Envelope: `{ channel, type, message?, payload, sentAt }`. Anything unknown or malformed is dropped.
enum WrexhamWidgetMessage: Equatable {
    case ready(protocolVersion: Int)
    case error(reason: String, isTerminal: Bool)
    /// iOS only, not in protocol v1: the height of the widget's content in points.
    case contentHeight(CGFloat)
    case userEvent(action: String, value: String?)

    private enum Limits {
        static let maxContentHeight: Double = 1000
        static let tokenPattern = "^[a-z][a-z0-9_]{0,63}$"
        static let valuePattern = "^[a-z0-9][a-z0-9_]{0,31}$"
    }

    init?(body: Any, channel: String) {
        guard let envelope = body as? [String: Any],
              envelope["channel"] as? String == channel,
              let type = envelope["type"] as? String
        else { return nil }

        let message = envelope["message"] as? String
        let payload = envelope["payload"] as? [String: Any] ?? [:]

        switch (type, message) {
        case ("widget_ready", _):
            self = .ready(protocolVersion: (payload["protocol"] as? NSNumber)?.intValue ?? 0)
        case ("widget_error", _):
            guard let reason = payload["reason"] as? String, Self.isToken(reason) else { return nil }
            self = .error(reason: reason, isTerminal: (payload["terminal"] as? NSNumber)?.boolValue ?? false)
        case ("action", "content_height"):
            guard let height = (payload["height"] as? NSNumber)?.doubleValue,
                  height > 0, height <= Limits.maxContentHeight
            else { return nil }
            self = .contentHeight(CGFloat(height))
        case ("telemetry", "user_event"):
            guard let action = payload["user_action"] as? String, Self.isToken(action) else { return nil }
            let value = payload["action_value"] as? String
            if let value, !Self.matches(value, Limits.valuePattern) { return nil }
            self = .userEvent(action: action, value: value)
        default:
            return nil
        }
    }

    private static func isToken(_ string: String) -> Bool {
        return matches(string, Limits.tokenPattern)
    }

    private static func matches(_ string: String, _ pattern: String) -> Bool {
        return string.range(of: pattern, options: .regularExpression) != nil
    }
}
