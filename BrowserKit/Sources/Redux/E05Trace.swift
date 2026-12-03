// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

// E05 opt-in observation only: no injected actions, layout forcing, or readiness changes.
import Foundation
import UIKit

@MainActor
public enum E05Trace {
    public static let enabled = ProcessInfo.processInfo.environment["E05_HOME_PROBE"] == "1"
        && ProcessInfo.processInfo.arguments.contains("FIREFOX_TEST")
    private static var events: [[String: Any]] = []
    private static var dropped = 0
    private static var counter = 0
    private static var generations = NSMapTable<UIView, NSNumber>.weakToStrongObjects()
    public static var currentAction = "none"
    private static var applies: Set<Int> = []
    private static var nextApply = 0

    public static func record(_ kind: String, _ fields: [String: Any] = [:]) {
        guard enabled else { return }
        guard events.count < 20000 else { dropped += 1; return }
        var event = fields
        event["kind"] = kind
        event["sequence"] = events.count
        event["appUptime"] = ProcessInfo.processInfo.systemUptime
        event["action"] = currentAction
        events.append(event)
    }

    public static func beginApply(_ fields: [String: Any]) -> Int {
        guard enabled else { return 0 }
        nextApply += 1
        applies.insert(nextApply)
        var fields = fields
        fields["applyID"] = nextApply
        fields["outstanding"] = applies.count
        record("apply-begin", fields)
        return nextApply
    }

    public static func endApply(_ identifier: Int) {
        guard enabled else { return }
        applies.remove(identifier)
        record("apply-complete", ["applyID": identifier, "outstanding": applies.count])
    }

    public static func viewInfo(_ view: UIView) -> [String: Any] {
        let generation: NSNumber
        if let found = generations.object(forKey: view) { generation = found } else {
            counter += 1
            generation = NSNumber(value: counter)
            generations.setObject(generation, forKey: view)
        }
        let frame = view.convert(view.bounds, to: nil)
        var hidden = false
        var alpha: CGFloat = 1
        var ancestor: UIView? = view
        while let current = ancestor {
            hidden = hidden || current.isHidden
            alpha *= current.alpha
            ancestor = current.superview
        }
        return ["generation": generation, "identifier": view.accessibilityIdentifier ?? "",
                "class": String(describing: type(of: view)), "attached": view.window != nil,
                "hiddenByAncestor": hidden, "effectiveAlpha": alpha,
                "frame": [frame.origin.x, frame.origin.y, frame.width, frame.height]]
    }

    public static func recordView(_ kind: String, _ view: UIView) {
        guard enabled else { return }
        record(kind, viewInfo(view))
    }

    // A targeted inventory at lifecycle/marker boundaries, not a continuous AX hierarchy poll.
    public static func capture(_ root: UIView, identifiers: Set<String>, reason: String) {
        guard enabled else { return }
        var matches: [[String: Any]] = []
        func visit(_ view: UIView) {
            if let identifier = view.accessibilityIdentifier, identifiers.contains(identifier) {
                matches.append(viewInfo(view))
            }
            for child in view.subviews { visit(child) }
        }
        visit(root)
        record("view-inventory", ["reason": reason, "views": matches])
    }

    public static func receipt() -> [String: Any] {
        ["appUptime": ProcessInfo.processInfo.systemUptime, "events": events, "dropped": dropped,
         "outstandingApplies": applies.count, "instrumentation": "E05-v1"]
    }
}
