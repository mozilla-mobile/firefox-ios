// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common

/// Used to describe an action that can be dispatched by the redux store
public protocol Action: Sendable, CustomDebugStringConvertible {
    var windowUUID: WindowUUID { get }
    var actionType: ActionType { get }
}

extension Action {
    func displayString() -> String {
        let className = String(describing: Self.self)
        return "\(className) \(actionType)"
    }

    public var debugDescription: String {
        let className = String(describing: type(of: self))
        return "<\(className)> Type: \(actionType) Window: \(windowUUID.uuidString.prefix(4))"
    }
}

public protocol ActionType: Sendable {}

/// Used to describe an action that can be dispatched by the redux store.
/// `ModernAction` is the replacement for the old `Action` and `ActionType` protocols, which will be deprecated soon.
public protocol ModernAction: Sendable,
                              CustomStringConvertible,
                              CustomDebugStringConvertible {
    var description: String { get }
    var debugDescription: String { get }
}

public extension ModernAction {
    var description: String {
        return debugDescription
    }

    /// It is important we redact the default behaviour to print an action's full payload, especially in debug logs (e.g.
    /// Sentry stack traces, breadcrumbs, etc.). Otherwise, we risk leaking private user info, such as URLs the user browses
    /// to (e.g. `urlDidChange`).
    var debugDescription: String {
        let mirror = Mirror(reflecting: self)
        let enumTypeName = "\(mirror.subjectType)"

        return "\(enumTypeName).\(getEnumCaseName(for: self) ?? "unknown")"
    }

    /// Provides a Swift interface for a C function; this is what the underlying enum description/debugDescription APIs use.
    /// Since this is a Swift runtime symbol and not a hidden Apple framework API, this shouldn't be an issue. However, there
    /// are no guarantees this won't unexpectedly change in the future. The functionality has been confirmed stable since at
    /// least 2021 and likely much earlier.
    ///
    /// The alternative is a compromise where we cannot control the exact output of `debugDescription` and `description` via
    /// `CustomStringConvertible` and `CustomDebugStringConvertible`. We would have to decide a way for `ModernAction`s
    /// carrying sensitive information to be redacted from `debugDescription` (maybe a few strategic debugDescription
    /// overrides in sensitive `ModernAction` conforming types).
    @_silgen_name("swift_EnumCaseName")
    fileprivate func _getEnumCaseName<T>(_ value: T) -> UnsafePointer<CChar>?

    fileprivate func getEnumCaseName<T>(for value: T) -> String? {
        guard let stringPointer = _getEnumCaseName(value) else {
            return nil
        }

        return String(validatingCString: stringPointer)
    }
}
