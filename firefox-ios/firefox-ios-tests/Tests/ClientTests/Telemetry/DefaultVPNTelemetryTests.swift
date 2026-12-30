// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import AppAttestKit
import Glean
import VPNKit
import XCTest

@testable import Client

final class DefaultVPNTelemetryTests: XCTestCase {
    var gleanWrapper: MockGleanWrapper!
    var targetingEvents: TargetingEventRecorder!

    override func setUp() {
        super.setUp()
        gleanWrapper = MockGleanWrapper()
        targetingEvents = TargetingEventRecorder()
    }

    override func tearDown() {
        gleanWrapper = nil
        targetingEvents = nil
        super.tearDown()
    }

    func test_record_attestationSucceeded_recordsEvent() throws {
        let subject = createSubject()
        let event = GleanMetrics.VpnAttestation.succeeded

        subject.record(.attestationSucceeded)

        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)
        XCTAssertEqual(gleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 0)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_record_attestationFailed_recordsEventWithReason() throws {
        let subject = createSubject()
        let event = GleanMetrics.VpnAttestation.failed
        typealias EventExtrasType = GleanMetrics.VpnAttestation.FailedExtra

        subject.record(.attestationFailed(reason: .keyUnusable))

        let savedExtras = try XCTUnwrap(gleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(gleanWrapper.recordEventNoExtraCalled, 0)
        XCTAssertEqual(savedExtras.failureReason, "key_unusable")
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordConnectionSucceeded_recordsStartedEventWithoutError() throws {
        let subject = createSubject()
        let event = GleanMetrics.Vpn.connectionStarted
        typealias EventExtrasType = GleanMetrics.Vpn.ConnectionStartedExtra

        subject.recordConnectionSucceeded(source: .settings, countryCode: "DE", isUsingFallback: true)

        let savedExtras = try XCTUnwrap(gleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(savedExtras.source, "settings")
        XCTAssertEqual(savedExtras.countryCode, "DE")
        XCTAssertEqual(savedExtras.isUsingFallback, true)
        XCTAssertNil(savedExtras.error)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordConnectionFailed_recordsStartedEventWithError() throws {
        let subject = createSubject()
        let event = GleanMetrics.Vpn.connectionStarted
        typealias EventExtrasType = GleanMetrics.Vpn.ConnectionStartedExtra

        subject.recordConnectionFailed(source: .settings, countryCode: "REC", error: .noServerFound)

        let savedExtras = try XCTUnwrap(gleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(savedExtras.source, "settings")
        XCTAssertEqual(savedExtras.countryCode, "REC")
        XCTAssertEqual(savedExtras.error, "no_server_found")
        XCTAssertNil(savedExtras.isUsingFallback)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordConnectionSucceeded_withLaunchDefaultSource_recordsSource() throws {
        let subject = createSubject()
        typealias EventExtrasType = GleanMetrics.Vpn.ConnectionStartedExtra

        subject.recordConnectionSucceeded(source: .launchDefault, countryCode: "REC", isUsingFallback: false)

        let savedExtras = try XCTUnwrap(gleanWrapper.savedExtras.first as? EventExtrasType)
        XCTAssertEqual(savedExtras.source, "launch_default")
    }

    func test_recordAlertOptionSelected_withLaunchError_recordsErrorTypeAndOption() throws {
        let subject = createSubject()
        let event = GleanMetrics.VpnSessionErrorAlert.optionSelected
        typealias EventExtrasType = GleanMetrics.VpnSessionErrorAlert.OptionSelectedExtra

        subject.recordAlertOptionSelected(.closeAllTabs, alertType: .launchError)

        let savedExtras = try XCTUnwrap(gleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(savedExtras.errorType, "launch_error")
        XCTAssertEqual(savedExtras.option, "close_all_tabs")
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordConnectionStopped_recordsEventWithSource() throws {
        let subject = createSubject()
        let event = GleanMetrics.Vpn.connectionStopped
        typealias EventExtrasType = GleanMetrics.Vpn.ConnectionStoppedExtra

        subject.recordConnectionStopped(source: .closeAllTabs)

        let savedExtras = try XCTUnwrap(gleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(savedExtras.source, "close_all_tabs")
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordOnboardingShown_recordsEvent() throws {
        let subject = createSubject()
        let event = GleanMetrics.Vpn.onboardingShown

        subject.recordOnboardingShown()

        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)
        XCTAssertEqual(gleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 0)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordOnboardingCancelled_recordsEvent() throws {
        let subject = createSubject()
        let event = GleanMetrics.Vpn.onboardingCancelled

        subject.recordOnboardingCancelled()

        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)
        XCTAssertEqual(gleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 0)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordOnboardingPrimaryButtonTapped_recordsEvent() throws {
        let subject = createSubject()
        let event = GleanMetrics.Vpn.onboardingPrimaryButtonTapped

        subject.recordOnboardingPrimaryButtonTapped()

        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)
        XCTAssertEqual(gleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 0)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordOnboardingLearnMoreLinkTapped_recordsEvent() throws {
        let subject = createSubject()
        let event = GleanMetrics.Vpn.onboardingLearnMoreLinkTapped

        subject.recordOnboardingLearnMoreLinkTapped()

        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)
        XCTAssertEqual(gleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 0)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordLeakGuardToastShown_recordsEventWithBlockedAPI() throws {
        let subject = createSubject()
        let event = GleanMetrics.Vpn.leakGuardToastShown
        typealias EventExtrasType = GleanMetrics.Vpn.LeakGuardToastShownExtra

        subject.recordLeakGuardToastShown(blockedAPI: .webAuthn)

        let savedExtras = try XCTUnwrap(gleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)
        XCTAssertEqual(gleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(savedExtras.blockedApi, "webauthn")
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_leakGuardBlockedAPI_mapsProxyLeakGuardAPIs() {
        XCTAssertEqual(VPNLeakGuardBlockedAPI(.directConnection).rawValue, "webrtc")
        XCTAssertEqual(VPNLeakGuardBlockedAPI(.webAuthnRelatedOrigin).rawValue, "webauthn")
    }

    func test_connectionFailureReason_mapsErrors() {
        let usage = VPNProxyUsage(
            max: 5_368_709_120,
            remaining: 0,
            reset: Date(),
            unlimited: false
        )

        let cases: [(Error, String)] = [
            (VPNError.notSignedIn, "not_signed_in"),
            (VPNError.noServerFound, "no_server_found"),
            (VPNError.proxyURLCannotBeGenerated, "proxy_url_cannot_be_generated"),
            (VPNError.tokenProviderUnavailable, "token_provider_unavailable"),
            (URLError(.notConnectedToInternet), "network"),
            (AppAttestServiceError.serverError(statusCode: 503, description: ""), "server_error"),
            (AppAttestServiceError.appAttestNotSupported, "attestation_unsupported"),
            (AppAttestServiceError.invalidKeyID, "attestation"),
            (AppAttestServiceError.missingKeyID, "attestation"),
            (AppAttestServiceError.invalidChallenge, "attestation"),
            (AppAttestServiceError.keychain(description: ""), "keychain"),
            (AppAttestServiceError.invalidPayload, "invalid_response"),
            (AppAttestServiceError.invalidURL(description: ""), "invalid_url"),
            (VPNAuthError.quotaExceeded(usage), "quota_exceeded"),
            (VPNAuthError.sessionRejected, "auth"),
            (CancellationError(), "unknown")
        ]

        for (error, expected) in cases {
            XCTAssertEqual(VPNConnectionFailureReason(error).rawValue, expected, "Wrong reason for \(error)")
        }
    }

    func test_recordConnectionSucceeded_doesNotRecordTargetingEvent() {
        let subject = createSubject()

        subject.recordConnectionSucceeded(source: .launchDefault, countryCode: "DE", isUsingFallback: false)

        XCTAssertTrue(targetingEvents.events.isEmpty)
    }

    func test_recordVPNSettingChanged_enabled_recordsTargetingEvent() {
        let subject = createSubject()

        subject.recordVPNSettingChanged(isEnabled: true)

        XCTAssertEqual(targetingEvents.events, [BehavioralTargetingEvent.vpnEnabledByUser])
    }

    func test_recordVPNSettingChanged_disabled_doesNotRecordTargetingEvent() {
        let subject = createSubject()

        subject.recordVPNSettingChanged(isEnabled: false)

        XCTAssertTrue(targetingEvents.events.isEmpty)
    }

    func test_recordOnboardingShown_recordsTargetingEvent() {
        let subject = createSubject()

        subject.recordOnboardingShown()

        XCTAssertEqual(targetingEvents.events, [BehavioralTargetingEvent.vpnOnboardingShown])
    }

    func test_recordOnboardingCancelled_recordsTargetingEvent() {
        let subject = createSubject()

        subject.recordOnboardingCancelled()

        XCTAssertEqual(targetingEvents.events, [BehavioralTargetingEvent.vpnOnboardingDismissed])
    }

    func test_recordOnboardingPrimaryButtonTapped_recordsTargetingEvent() {
        let subject = createSubject()

        subject.recordOnboardingPrimaryButtonTapped()

        XCTAssertEqual(targetingEvents.events, [BehavioralTargetingEvent.vpnOnboardingPrimaryButtonTapped])
    }

    func test_recordOnboardingLearnMoreLinkTapped_recordsTargetingEvent() {
        let subject = createSubject()

        subject.recordOnboardingLearnMoreLinkTapped()

        XCTAssertEqual(targetingEvents.events, [BehavioralTargetingEvent.vpnOnboardingLearnMoreTapped])
    }

    private func createSubject() -> DefaultVPNTelemetry {
        let recorder = targetingEvents!
        return DefaultVPNTelemetry(gleanWrapper: gleanWrapper, recordTargetingEvent: { recorder.record($0) })
    }
}

final class TargetingEventRecorder: @unchecked Sendable {
    private(set) var events: [String] = []

    func record(_ event: String) {
        events.append(event)
    }
}
