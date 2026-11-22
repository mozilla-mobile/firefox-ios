// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

final class WrexhamWidgetMessageTests: XCTestCase {
    private let channel = WrexhamWidgetConfiguration.channel

    func test_ready_parsesProtocolVersion() {
        let message = WrexhamWidgetMessage(body: envelope(type: "widget_ready", payload: ["protocol": 1]), channel: channel)
        XCTAssertEqual(message, .ready(protocolVersion: 1))
    }

    func test_error_parsesReasonAndTerminal() {
        let body = envelope(type: "widget_error", payload: ["reason": "render_failed", "terminal": true])
        XCTAssertEqual(WrexhamWidgetMessage(body: body, channel: channel), .error(reason: "render_failed", isTerminal: true))
    }

    func test_contentHeight_parsesHeight() {
        let body = envelope(type: "action", message: "content_height", payload: ["height": 186])
        XCTAssertEqual(WrexhamWidgetMessage(body: body, channel: channel), .contentHeight(186))
    }

    func test_contentHeight_rejectsOutOfRangeValues() {
        for height in [0, -10, 5000] {
            let body = envelope(type: "action", message: "content_height", payload: ["height": height])
            XCTAssertNil(WrexhamWidgetMessage(body: body, channel: channel))
        }
    }

    func test_userEvent_parsesActionAndValue() {
        let body = envelope(type: "telemetry",
                            message: "user_event",
                            payload: ["user_action": "link_open", "action_value": "match_details"])
        XCTAssertEqual(WrexhamWidgetMessage(body: body, channel: channel),
                       .userEvent(action: "link_open", value: "match_details"))
    }

    func test_userEvent_rejectsValuesThatBreakProtocolRules() {
        let body = envelope(type: "telemetry",
                            message: "user_event",
                            payload: ["user_action": "link_open", "action_value": "https://example.com"])
        XCTAssertNil(WrexhamWidgetMessage(body: body, channel: channel))
    }

    func test_rejectsOtherChannels() {
        let body = envelope(type: "widget_ready", payload: ["protocol": 1], channel: "travel_widget")
        XCTAssertNil(WrexhamWidgetMessage(body: body, channel: channel))
    }

    func test_rejectsUnknownTypesAndNonDictionaries() {
        XCTAssertNil(WrexhamWidgetMessage(body: envelope(type: "something_new"), channel: channel))
        XCTAssertNil(WrexhamWidgetMessage(body: "widget_ready", channel: channel))
    }

    private func envelope(type: String,
                          message: String? = nil,
                          payload: [String: Any] = [:],
                          channel: String = WrexhamWidgetConfiguration.channel) -> [String: Any] {
        var envelope: [String: Any] = [
            "channel": channel,
            "type": type,
            "payload": payload,
            "sentAt": "2026-11-22T12:00:00Z"
        ]
        envelope["message"] = message
        return envelope
    }
}
