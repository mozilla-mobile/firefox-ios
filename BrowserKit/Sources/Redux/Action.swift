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
/// `ModernAction` is the replacement for the old `Action` and `ActionType` protocols, which will be deprecated
/// in the future.
public protocol ModernAction: Sendable {
    var description: String { get }
    var debugDescription: String { get }
}

public extension ModernAction {
    /// The enum case name, without its associated values. Relies on `ModernAction` types being enums.
    var caseName: String {
        Mirror(reflecting: self).children.first?.label ?? "\(self)"
    }

    var description: String { debugDescription }

    /// Always redacted since payloads can contain user data (search terms, URLs, etc.). Matches the legacy `Action`
    /// format without the window, e.g. `<MyAction> Type: didSubmitSearchTerm`. Don't interpolate or print an action
    /// directly, since that doesn't go through this property and would expose the payload.
    var debugDescription: String {
        "<\(type(of: self))> Type: \(caseName)"
    }
}
