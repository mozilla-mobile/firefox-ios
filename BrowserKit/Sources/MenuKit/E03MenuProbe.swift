// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

// E03 diagnostic instrumentation. Opt-in only; not a production readiness contract.
import UIKit

@MainActor
public enum E03MenuProbe {
    public static var enabled: Bool {
        ProcessInfo.processInfo.environment["E03_MENU_PROBE"] == "1" &&
        ProcessInfo.processInfo.arguments.contains("FIREFOX_TEST")
    }
    public static var reload: ((Bool) -> Bool)?
    private static var generation = 0
    private static var events: [[String: Any]] = []
    private static var dropped = 0

    static func nextGeneration() -> Int {
        guard enabled else { return 0 }
        generation += 1
        return generation
    }

    public static func record(_ kind: String, fields: [String: Any] = [:]) {
        guard enabled else { return }
        guard events.count < 4000 else { dropped += 1; return }
        var event = fields
        event["kind"] = kind
        event["sequence"] = events.count
        event["appUptime"] = ProcessInfo.processInfo.systemUptime
        events.append(event)
    }

    static func recordView(_ kind: String, view: UIView, generation: Int) {
        guard enabled else { return }
        let frame = view.convert(view.bounds, to: nil)
        record(kind, fields: [
            "generation": generation,
            "identifier": view.accessibilityIdentifier ?? "",
            "attached": view.window != nil,
            "hidden": view.isHidden,
            "alpha": view.alpha,
            "frame": [frame.origin.x, frame.origin.y, frame.width, frame.height]
        ])
    }

    public static func captureViews(in root: UIView) {
        guard enabled else { return }
        if let value = root.accessibilityValue, value.hasPrefix("E03:"),
           let generation = Int(value.dropFirst(4)) {
            recordView("visible-generation", view: root, generation: generation)
        }
        for child in root.subviews { captureViews(in: child) }
    }

    public static func receipt() -> [String: Any] {
        ["appUptime": ProcessInfo.processInfo.systemUptime, "events": events,
         "dropped": dropped, "instrumentation": "E03-v1"]
    }

    public static func command(_ command: String) -> Bool {
        record("command", fields: ["command": command])
        if command == "swap" { return reload?(true) ?? false }
        if command == "burst" {
            guard reload != nil else { return false }
            // Requested spacing is not asserted as actual spacing; every execution is timestamped.
            Task { @MainActor in
                for index in 1...9 {
                    try? await Task.sleep(nanoseconds: 4_000_000)
                    let executed = reload?(false) ?? false
                    record("burst-step", fields: ["index": index, "executed": executed])
                }
                record("burst-complete")
            }
        }
        return true
    }
}
