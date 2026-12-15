// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

/// Describes how the ping under test reaches `GleanPingServer`.
enum PingSubmission {
    /// Use the `glean?sendPing=` deeplink to force a ping to submit. Good for the `events` ping.
    case deeplink
    /// Wait for the app to submit the ping on its own schedule. Good for pings like `installation`, `onboarding`, etc.
    case appSubmitted
}

/// A point in the test's timeline. Assertions given a mark only consider pings received after it.
struct TelemetryMark {
    fileprivate let pingCount: Int
    // swiftlint:disable:next unneeded_synthesized_initializer
    fileprivate init(pingCount: Int) {
        self.pingCount = pingCount
    }
}

/// Asserts on the Glean telemetry the app uploads to `GleanPingServer`. The server records every ping from app launch until
/// the test ends, so assertions can cover anything the app sends during a given test.
@MainActor
final class TelemetryVerifier {
    private let server: GleanPingServer
    private let springboardScreen: SpringboardScreen
    private let urlScheme: String

    /// - Parameter urlScheme: Internal URL scheme of the build under test, used to deliver Glean deeplinks.
    init(server: GleanPingServer, urlScheme: String, springboardScreen: SpringboardScreen = SpringboardScreen()) {
        self.server = server
        self.urlScheme = urlScheme
        self.springboardScreen = springboardScreen
    }

    /// Marks a current point in the test (e.g. right before a UI interaction) to assert only on what follows. Useful for
    /// ensuring a ping is only sent after some interaction, but not before.
    func mark() -> TelemetryMark {
        TelemetryMark(pingCount: server.pings.count)
    }

    /// Fails unless a `pingName` ping reports `category.name` with `extras` exactly `count` times. Extras not listed in
    /// `extras` are ignored.
    ///
    /// - Parameters:
    ///   - pingName: The ping carrying the event, from `GleanPingName`.
    ///   - submission: Whether to submit the ping through a deeplink, or wait for the app to send it.
    ///   - since: Only consider pings received after this mark. Defaults to app launch.
    func assertEventRecorded(
        category: String,
        name: String,
        extras: [String: String] = [:],
        count: Int = 1,
        inPing pingName: GleanPingName = .events,
        submission: PingSubmission = .deeplink,
        since mark: TelemetryMark? = nil,
        timeout: TimeInterval = TIMEOUT,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        // For deeplink submissions, force that ping to send now. This will briefly background the app.
        if submission == .deeplink {
            guard #available(iOS 16.4, *) else {
                XCTFail("Submitting Glean pings through a deeplink needs iOS 16.4 or newer", file: file, line: line)
                return
            }
            springboardScreen.openDeeplinkFromOutsideApp(Deeplink.gleanSendPing(pingName).url(scheme: urlScheme))
        }

        let server = server
        let startIndex = mark?.pingCount ?? 0
        let received = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                Self.events(in: Self.pings(from: server, since: startIndex), pingName: pingName)
                    .filter { $0.matches(category: category, name: name, extras: extras) }
                    .count >= count
            },
            object: nil
        )
        _ = XCTWaiter().wait(for: [received], timeout: timeout)
        attachPings(server.pings, rejected: server.rejected)

        let events = Self.events(in: Self.pings(from: server, since: startIndex), pingName: pingName)
        let matches = events.filter { $0.matches(category: category, name: name, extras: extras) }

        XCTAssertEqual(
            matches.count,
            count,
            "Expected \(count) \(category).\(name) event(s) with \(extras) in \(pingName) pings. "
                + "Events received: \(events)"
                + rejectedNote(server.rejected),
            file: file,
            line: line
        )
    }

    /// Waits up to `timeout` seconds for the app to send a ping named `pingName`, and fails if it doesn't.
    /// - Parameter since: Only consider pings received after this mark. Defaults to every ping since app launch.
    /// - Returns: The first matching ping, or `nil` if none arrived in time.
    @discardableResult
    func assertPingSent(
        _ pingName: GleanPingName,
        since mark: TelemetryMark? = nil,
        within timeout: TimeInterval = TIMEOUT,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> GleanPing? {
        let server = server
        let startIndex = mark?.pingCount ?? 0
        let sent = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                Self.pings(from: server, since: startIndex).contains { $0.name == pingName }
            },
            object: nil
        )
        _ = XCTWaiter().wait(for: [sent], timeout: timeout)
        attachPings(server.pings, rejected: server.rejected)

        let pings = Self.pings(from: server, since: startIndex)
        let ping = pings.first { $0.name == pingName }
        XCTAssertNotNil(
            ping,
            "Expected a \(pingName.rawValue) ping within \(timeout)s. Pings received: \(pings.map(\.name))"
                + rejectedNote(server.rejected),
            file: file,
            line: line
        )
        return ping
    }

    /// Always waits exactly `duration` seconds and fails if the app sends a ping named `pingName` during that time.
    /// - Parameter since: Also fail for matching pings received after this mark. Defaults to every ping since app launch.
    /// NOTE: If UI Telemetry tests are taking too long to execute with this method, we can lower the default `TIMEOUT`.
    func assertPingNotSent(
        _ pingName: GleanPingName,
        since mark: TelemetryMark? = nil,
        within duration: TimeInterval = TIMEOUT,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let server = server
        let startIndex = mark?.pingCount ?? 0
        let sent = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                Self.pings(from: server, since: startIndex).contains { $0.name == pingName }
            },
            object: nil
        )
        sent.isInverted = true
        _ = XCTWaiter().wait(for: [sent], timeout: duration)
        attachPings(server.pings, rejected: server.rejected)

        let pings = Self.pings(from: server, since: startIndex)
        XCTAssertFalse(
            pings.contains { $0.name == pingName },
            "Expected no \(pingName) ping. Pings received: \(pings.map(\.name.rawValue))" + rejectedNote(server.rejected),
            file: file,
            line: line
        )
    }

    // MARK: Private Helpers

    nonisolated private static func pings(from server: GleanPingServer, since startIndex: Int) -> [GleanPing] {
        Array(server.pings.dropFirst(startIndex))
    }

    nonisolated private static func events(in pings: [GleanPing], pingName: GleanPingName) -> [GleanEvent] {
        pings.filter { $0.name == pingName }.flatMap(\.events)
    }

    nonisolated private static func metrics(in pings: [GleanPing], pingName: GleanPingName) -> [GleanMetrics] {
        pings.filter { $0.name == pingName }.compactMap(\.metrics)
    }

    private func rejectedNote(_ rejected: [RejectedRequest]) -> String {
        rejected.isEmpty ? "" : ". Requests not read as Glean pings: \(rejected.map(\.description))"
    }

    /// Keeps the received `events` pings in the test report, whether the test passes or fails, as evidence of
    /// what the app actually sent.
    private func attachPings(_ pings: [GleanPing], rejected: [RejectedRequest]) {
        XCTContext.runActivity(named: "Glean pings") { activity in
            var summaryText = "Pings received: \(pings.map(\.name.rawValue).joined(separator: ", "))"
            if !rejected.isEmpty {
                let rejectedList = rejected.map(\.description).joined(separator: "\n")
                summaryText += "\nRequests not read as Glean pings:\n\(rejectedList)"
            }
            let summary = XCTAttachment(string: summaryText)
            summary.name = "Pings received"
            summary.lifetime = .keepAlways
            activity.add(summary)

            var countByName: [String: Int] = [:]
            for ping in pings {
                let index = countByName[ping.name.rawValue, default: 0] + 1
                countByName[ping.name.rawValue] = index
                let attachment = XCTAttachment(data: ping.prettyJSON, uniformTypeIdentifier: "public.json")
                attachment.name = "\(ping.name) ping \(index).json"
                attachment.lifetime = .keepAlways
                activity.add(attachment)
            }

            for (index, rejection) in rejected.enumerated() {
                let attachment = XCTAttachment(data: rejection.body, uniformTypeIdentifier: "public.data")
                attachment.name = "rejected request \(index + 1)"
                attachment.lifetime = .keepAlways
                activity.add(attachment)
            }
        }
    }
}
