// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Network
import Shared
import TestKit
import VPNKit
import XCTest
@testable import Client

@available(iOS 17.0, *)
@MainActor
final class VPNManagerTests: XCTestCase {
    private var mockLogger: MockLogger!
    private var mockProfile: MockProfile!
    private var mockTabManager: MockTabManager!
    private var mockWindowManager: MockWindowManager!
    private var mockGuardian: MockVPNGuardian!
    private var mockServerManager: MockVPNServerManager!
    private var mockProxyConfigurator: MockProxyConfigurator!
    private var mockAuthCreator: MockVPNAuthCreator!
    private var leakNoticeTracker: ProxyLeakGuardNoticeTracker!
    private var mockFeatureFlags: MockNimbusFeatureFlags!

    override func setUp() async throws {
        try await super.setUp()
        mockLogger = MockLogger()
        mockProfile = makeProfile()
        mockTabManager = MockTabManager()
        mockWindowManager = MockWindowManager(
            wrappedManager: WindowManagerImplementation(),
            tabManager: mockTabManager
        )
        mockWindowManager.overrideWindows = true
        mockGuardian = MockVPNGuardian()
        mockServerManager = MockVPNServerManager()
        mockProxyConfigurator = MockProxyConfigurator()
        mockAuthCreator = MockVPNAuthCreator()
        leakNoticeTracker = ProxyLeakGuardNoticeTracker()
        mockFeatureFlags = MockNimbusFeatureFlags()
        mockFeatureFlags.enabledFlags = [.vpnReloadAfterExpiredPass]
        DependencyHelperMock().bootstrapDependencies(
            injectedProfile: mockProfile,
            injectedWindowManager: mockWindowManager
        )
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        mockLogger = nil
        mockProfile = nil
        mockTabManager = nil
        mockWindowManager = nil
        mockGuardian = nil
        mockServerManager = nil
        mockProxyConfigurator = nil
        mockAuthCreator = nil
        leakNoticeTracker = nil
        mockFeatureFlags = nil
        try await super.tearDown()
    }

    // MARK: - start

    func testStart_setsIsRunning() async throws {
        let subject = createSubject()

        try await subject.start(countryCode: nil)

        XCTAssertTrue(subject.isRunning)
    }

    func testStart_startsPassRotation() async throws {
        let rotationStarted = expectation(description: "Pass rotation started")
        mockGuardian.onPassRotation = { rotationStarted.fulfill() }
        let subject = createSubject()

        try await subject.start(countryCode: nil)
        await fulfillment(of: [rotationStarted], timeout: 1)

        XCTAssertEqual(mockGuardian.passRotationInitialPasses.map(\.bearerToken), ["initial-token"])
    }

    func testStart_whenPassRotates_appliesProxyWithoutSessionReset() async throws {
        let subject = createSubject()
        try await subject.start(countryCode: nil)
        let rotationApplied = expectation(description: "Rotated pass applied")
        mockProxyConfigurator.onApply = { rotationApplied.fulfill() }

        mockGuardian.rotation.continuation.yield(makePass(token: "rotated-token"))
        await fulfillment(of: [rotationApplied], timeout: 1)

        XCTAssertEqual(mockProxyConfigurator.params.count, 2)
        let rotationCall = try XCTUnwrap(mockProxyConfigurator.params.last)
        XCTAssertEqual(rotationCall.configs.count, 1)
        XCTAssertFalse(rotationCall.forcingSessionReset)
        XCTAssertEqual(mockTabManager.tearDownWebViewsForProxyChangeCalled, 1)
        XCTAssertEqual(mockTabManager.restoreSelectedTabForProxyChangeCalled, 1)
    }

    func testStart_KicksOffWebViewReloadAndProxyApplication() async throws {
        let subject = createSubject()

        try await subject.start(countryCode: nil)

        XCTAssertEqual(mockTabManager.tearDownWebViewsForProxyChangeCalled, 1)
        XCTAssertEqual(mockTabManager.restoreSelectedTabForProxyChangeCalled, 1)
        XCTAssertEqual(mockProxyConfigurator.params.count, 1)
        let params = try XCTUnwrap(mockProxyConfigurator.params.first)
        XCTAssertEqual(params.configs.count, 1)
        XCTAssertTrue(params.forcingSessionReset)
    }

    func testStart_whenGetPassFails_throwsAndDoesNotApplyProxy() async {
        mockGuardian.passResult = .failure(URLError(.notConnectedToInternet))
        let subject = createSubject()

        await assertStartThrows(subject)

        XCTAssertEqual(mockServerManager.selectServerCalled, 0)
        XCTAssertTrue(mockProxyConfigurator.params.isEmpty)
        XCTAssertEqual(mockTabManager.tearDownWebViewsForProxyChangeCalled, 0)
        XCTAssertTrue(mockGuardian.passRotationInitialPasses.isEmpty)
        XCTAssertFalse(subject.isRunning)
    }

    func testStart_whenNoServerFound_throwsAndDoesNotApplyProxy() async {
        mockServerManager.server = nil
        let subject = createSubject()

        await assertStartThrows(subject)

        XCTAssertEqual(mockServerManager.selectServerCalled, 1)
        XCTAssertTrue(mockProxyConfigurator.params.isEmpty)
        XCTAssertEqual(mockTabManager.tearDownWebViewsForProxyChangeCalled, 0)
        XCTAssertTrue(mockGuardian.passRotationInitialPasses.isEmpty)
        XCTAssertFalse(subject.isRunning)
    }

    func testStart_whenTokenProviderUnavailable_throwsAndDoesNotApplyProxy() async {
        let subject = createSubject(injectGuardian: false)

        await assertStartThrows(subject)

        XCTAssertEqual(mockAuthCreator.makeTokenProviderCalled, 1)
        XCTAssertEqual(mockServerManager.selectServerCalled, 0)
        XCTAssertTrue(mockProxyConfigurator.params.isEmpty)
        XCTAssertEqual(mockTabManager.tearDownWebViewsForProxyChangeCalled, 0)
        XCTAssertFalse(subject.isRunning)
    }

    func testStart_selectsServerFromServerManager() async throws {
        mockProfile.prefs.setString(VPNEnvironment.prod.rawValue, forKey: PrefsKeys.VPNSettings.endpointEnvironment)
        let subject = createSubject()

        try await subject.start(countryCode: nil)

        XCTAssertEqual(mockServerManager.selectServerCalled, 1)
        XCTAssertEqual(mockProxyConfigurator.params.count, 1)
    }

    func testStart_selectsServerForCountryCode() async throws {
        let subject = createSubject()

        try await subject.start(countryCode: "DE")

        XCTAssertEqual(mockServerManager.selectServerCountryCodes, ["DE"])
    }

    // MARK: - start with pass timeout

    func testStart_withPassTimeout_whenPassArrivesInTime_connects() async throws {
        let subject = createSubject()

        try await subject.start(countryCode: nil, passTimeout: 5)

        XCTAssertTrue(subject.isRunning)
    }

    func testStart_withPassTimeout_whenPassIsSlow_throwsTimedOutWithoutWaitingForPass() async {
        mockGuardian.passDelay = 3
        let subject = createSubject()
        let startDate = Date()

        do {
            try await subject.start(countryCode: nil, passTimeout: 0.1)
            XCTFail("Expected start to time out")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .timedOut)
        } catch {
            XCTFail("Expected URLError.timedOut, got \(error)")
        }

        XCTAssertLessThan(Date().timeIntervalSince(startDate), 1.5)
        XCTAssertFalse(subject.isRunning)
    }

    func testStart_withPassTimeout_whenQuotaExceeded_throwsQuotaExceeded() async {
        let usage = VPNProxyUsage(max: 1_000, remaining: 0, reset: .distantFuture, unlimited: false)
        mockGuardian.passResult = .failure(VPNAuthError.quotaExceeded(usage))
        let subject = createSubject()

        do {
            try await subject.start(countryCode: nil, passTimeout: 5)
            XCTFail("Expected start to throw quotaExceeded")
        } catch VPNAuthError.quotaExceeded(let thrownUsage) {
            XCTAssertEqual(thrownUsage, usage)
        } catch {
            XCTFail("Expected quotaExceeded, got \(error)")
        }
    }

    // MARK: - start while running

    func testStart_whenRunning_appliesServerForNewCountryCode() async throws {
        let subject = createSubject()
        try await subject.start(countryCode: nil)

        try await subject.start(countryCode: "DE")

        XCTAssertEqual(mockServerManager.selectServerCountryCodes, [nil, "DE"])
        XCTAssertEqual(mockProxyConfigurator.params.count, 2)
        let params = try XCTUnwrap(mockProxyConfigurator.params.last)
        XCTAssertEqual(params.configs.count, 1)
        XCTAssertTrue(params.forcingSessionReset)
        XCTAssertEqual(mockTabManager.tearDownWebViewsForProxyChangeCalled, 2)
        XCTAssertEqual(mockTabManager.restoreSelectedTabForProxyChangeCalled, 2)
        XCTAssertTrue(subject.isRunning)
    }

    func testStart_whenRunning_restartsPassRotationWithNewPass() async throws {
        let rotationStarted = expectation(description: "Pass rotation started")
        rotationStarted.expectedFulfillmentCount = 2
        mockGuardian.onPassRotation = { rotationStarted.fulfill() }
        let subject = createSubject()
        try await subject.start(countryCode: nil)
        mockGuardian.passResult = .success(makePass(token: "new-token"))

        try await subject.start(countryCode: "DE")
        await fulfillment(of: [rotationStarted], timeout: 1)

        XCTAssertEqual(mockGuardian.passRotationInitialPasses.map(\.bearerToken), ["initial-token", "new-token"])
    }

    func testStart_whenRunningAndGetPassFails_throwsAndKeepsCurrentProxy() async throws {
        let subject = createSubject()
        try await subject.start(countryCode: nil)
        mockGuardian.passResult = .failure(URLError(.notConnectedToInternet))

        do {
            try await subject.start(countryCode: "DE")
            XCTFail("Expected start to throw")
        } catch {}

        XCTAssertEqual(mockServerManager.selectServerCalled, 1)
        XCTAssertEqual(mockProxyConfigurator.params.count, 1)
        XCTAssertEqual(mockTabManager.tearDownWebViewsForProxyChangeCalled, 1)
        XCTAssertTrue(subject.isRunning)
    }

    func testStart_whenRunningAndNoServerFound_throwsAndKeepsCurrentProxy() async throws {
        let subject = createSubject()
        try await subject.start(countryCode: nil)
        mockServerManager.server = nil

        do {
            try await subject.start(countryCode: "DE")
            XCTFail("Expected start to throw")
        } catch {}

        XCTAssertEqual(mockProxyConfigurator.params.count, 1)
        XCTAssertEqual(mockTabManager.tearDownWebViewsForProxyChangeCalled, 1)
        XCTAssertTrue(subject.isRunning)
    }

    func testSelectedCountryCode_readsFromPref() {
        let subject = createSubject()

        mockProfile.prefs.setString("DE", forKey: PrefsKeys.VPNSettings.selectedCountryCode)

        XCTAssertEqual(subject.selectedCountryCode, "DE")
    }

    func testStart_whenSelectionFallsBack_savesFallbackCountry() async throws {
        mockServerManager.didFallBack = true
        let subject = createSubject()

        try await subject.start(countryCode: "DE")

        XCTAssertEqual(subject.selectedCountryCode, "US")
        XCTAssertEqual(mockProfile.prefs.stringForKey(PrefsKeys.VPNSettings.selectedCountryCode), "US")
    }

    // MARK: - events

    func testStart_emitsPassUpdated() async throws {
        let subject = createSubject()
        var iterator = subject.events.makeAsyncIterator()

        try await subject.start(countryCode: nil)

        let event = await iterator.next()
        guard case .passUpdated(let pass) = event else {
            return XCTFail("Expected passUpdated, got \(String(describing: event))")
        }
        XCTAssertEqual(pass.bearerToken, "initial-token")
    }

    func testStart_whenStartFails_emitsConnectionFailed() async {
        mockGuardian.passResult = .failure(URLError(.notConnectedToInternet))
        let subject = createSubject()
        var iterator = subject.events.makeAsyncIterator()

        await assertStartThrows(subject)

        let event = await iterator.next()
        XCTAssertEqual(event, .connectionFailed)
    }

    func testPassRotation_emitsPassUpdated() async throws {
        let subject = createSubject()
        var iterator = subject.events.makeAsyncIterator()
        try await subject.start(countryCode: nil)
        _ = await iterator.next()

        mockGuardian.rotation.continuation.yield(makePass(token: "rotated-token"))

        let event = await iterator.next()
        guard case .passUpdated(let pass) = event else {
            return XCTFail("Expected passUpdated, got \(String(describing: event))")
        }
        XCTAssertEqual(pass.bearerToken, "rotated-token")
    }

    func testPassRotationFailure_emitsRotationFailed() async throws {
        let subject = createSubject()
        var iterator = subject.events.makeAsyncIterator()
        try await subject.start(countryCode: nil)
        _ = await iterator.next()

        mockGuardian.rotation.continuation.finish(throwing: URLError(.notConnectedToInternet))

        let event = await iterator.next()
        XCTAssertEqual(event, .rotationFailed)
    }

    // MARK: - resumeRotation

    func testResumeRotation_withExpiredPass_reloadsTabsShowingConnectionErrorAfterRotation() async throws {
        mockGuardian.passResult = .success(makePass(token: "expired-token", expiresAt: Date().addingTimeInterval(-60)))
        let subject = createSubject()
        try await startAndResumeRotation(subject)

        try await yieldResumedRotation(count: 1)

        XCTAssertEqual(mockTabManager.reloadSelectedTabIfShowingErrorCodes, [NSURLErrorCannotConnectToHost])
    }

    func testResumeRotation_withExpiredPass_reloadsOnlyAfterFirstRotation() async throws {
        mockGuardian.passResult = .success(makePass(token: "expired-token", expiresAt: Date().addingTimeInterval(-60)))
        let subject = createSubject()
        try await startAndResumeRotation(subject)

        try await yieldResumedRotation(count: 2)

        XCTAssertEqual(mockTabManager.reloadSelectedTabIfShowingErrorCodes, [NSURLErrorCannotConnectToHost])
    }

    func testResumeRotation_withValidPass_doesNotReloadTabs() async throws {
        let subject = createSubject()
        try await startAndResumeRotation(subject)

        try await yieldResumedRotation(count: 1)

        XCTAssertTrue(mockTabManager.reloadSelectedTabIfShowingErrorCodes.isEmpty)
    }

    func testResumeRotation_withExpiredPass_whenFlagDisabled_doesNotReloadTabs() async throws {
        mockFeatureFlags.enabledFlags = []
        mockGuardian.passResult = .success(makePass(token: "expired-token", expiresAt: Date().addingTimeInterval(-60)))
        let subject = createSubject()
        try await startAndResumeRotation(subject)

        try await yieldResumedRotation(count: 1)

        XCTAssertTrue(mockTabManager.reloadSelectedTabIfShowingErrorCodes.isEmpty)
    }

    func testRotationAfterStart_withExpiredPass_doesNotReloadTabs() async throws {
        mockGuardian.passResult = .success(makePass(token: "expired-token", expiresAt: Date().addingTimeInterval(-60)))
        let subject = createSubject()
        try await subject.start(countryCode: nil)
        let rotationApplied = expectation(description: "Rotated pass applied")
        mockProxyConfigurator.onApply = { rotationApplied.fulfill() }

        mockGuardian.rotation.continuation.yield(makePass(token: "rotated-token"))
        await fulfillment(of: [rotationApplied], timeout: 1)

        XCTAssertTrue(mockTabManager.reloadSelectedTabIfShowingErrorCodes.isEmpty)
    }

    // MARK: - stop

    func testStart_whenServerSelectionFellBack_setsIsUsingFallback() async throws {
        mockServerManager.didFallBack = true
        let subject = createSubject()

        try await subject.start(countryCode: "DE")

        XCTAssertTrue(subject.isUsingFallback)
    }

    func testStop_clearsIsUsingFallback() async throws {
        mockServerManager.didFallBack = true
        let subject = createSubject()
        try await subject.start(countryCode: "DE")

        await subject.stop()

        XCTAssertFalse(subject.isUsingFallback)
    }

    func testStop_clearsProxyAndStopsRunning() async throws {
        let subject = createSubject()
        try await subject.start(countryCode: nil)

        await subject.stop()

        XCTAssertFalse(subject.isRunning)
        XCTAssertEqual(mockTabManager.tearDownWebViewsForProxyChangeCalled, 2)
        XCTAssertEqual(mockTabManager.restoreSelectedTabForProxyChangeCalled, 2)
        let stopCall = try XCTUnwrap(mockProxyConfigurator.params.last)
        XCTAssertTrue(stopCall.configs.isEmpty)
        XCTAssertTrue(stopCall.forcingSessionReset)
    }

    func testStop_resetsLeakNoticeForNextSession() async throws {
        let subject = createSubject()
        try await subject.start(countryCode: nil)
        XCTAssertTrue(leakNoticeTracker.shouldShowNotice())

        await subject.stop()

        XCTAssertTrue(leakNoticeTracker.shouldShowNotice())
    }

    func testStart_whenRunning_keepsLeakNoticeShown() async throws {
        let subject = createSubject()
        try await subject.start(countryCode: nil)
        XCTAssertTrue(leakNoticeTracker.shouldShowNotice())

        try await subject.start(countryCode: "DE")

        XCTAssertFalse(leakNoticeTracker.shouldShowNotice())
    }

    // MARK: - refreshUsage

    func testRefreshUsage_updatesUsageValues() async throws {
        mockGuardian.usageResult = .success(makeUsage(maxGB: 2, remainingGB: 1, reset: .distantFuture))
        let subject = createSubject()

        try await subject.refreshUsage()

        XCTAssertEqual(subject.dataLimitInGB, 2)
        XCTAssertEqual(subject.usedDataInGB, 1)
        XCTAssertEqual(subject.usageFraction, 0.5)
        XCTAssertFalse(subject.isLimitReached)
        XCTAssertFalse(subject.isRunning)
    }

    func testRefreshUsage_withNoDataRemaining_setsLimitReached() async throws {
        mockGuardian.usageResult = .success(makeUsage(maxGB: 2, remainingGB: 0, reset: .distantFuture))
        let subject = createSubject()

        try await subject.refreshUsage()

        XCTAssertTrue(subject.isLimitReached)
    }

    func testRefreshUsage_whenGuardianFails_throwsAndKeepsPreviousUsage() async throws {
        mockGuardian.usageResult = .success(makeUsage(maxGB: 2, remainingGB: 1, reset: .distantFuture))
        let subject = createSubject()
        try await subject.refreshUsage()
        mockGuardian.usageResult = .failure(URLError(.notConnectedToInternet))

        do {
            try await subject.refreshUsage()
            XCTFail("Expected refreshUsage to throw")
        } catch {}

        XCTAssertEqual(subject.dataLimitInGB, 2)
        XCTAssertEqual(subject.usedDataInGB, 1)
    }

    func testRefreshUsage_whenTokenProviderUnavailable_throws() async {
        let subject = createSubject(injectGuardian: false)

        do {
            try await subject.refreshUsage()
            XCTFail("Expected refreshUsage to throw")
        } catch VPNError.tokenProviderUnavailable {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - isUsageResetDue

    func testIsUsageResetDue_withNoUsage_isFalse() {
        let subject = createSubject()

        XCTAssertFalse(subject.isUsageResetDue)
        XCTAssertFalse(subject.isLimitReached)
    }

    func testIsUsageResetDue_withFutureReset_isFalse() async throws {
        mockGuardian.usageResult = .success(makeUsage(maxGB: 2, remainingGB: 0, reset: .distantFuture))
        let subject = createSubject()

        try await subject.refreshUsage()

        XCTAssertFalse(subject.isUsageResetDue)
    }

    func testIsUsageResetDue_withPastReset_isTrueAndClearsLimitReached() async throws {
        mockGuardian.usageResult = .success(makeUsage(maxGB: 2, remainingGB: 0, reset: .distantPast))
        let subject = createSubject()

        try await subject.refreshUsage()

        XCTAssertTrue(subject.isUsageResetDue)
        XCTAssertFalse(subject.isLimitReached)
    }

    // MARK: - Helpers

    private func createSubject(injectGuardian: Bool = true) -> VPNManager {
        let subject = VPNManager(
            logger: mockLogger,
            profile: mockProfile,
            windowManager: mockWindowManager,
            guardian: injectGuardian ? mockGuardian : nil,
            authCreator: mockAuthCreator,
            serverManager: mockServerManager,
            proxyApplier: mockProxyConfigurator,
            leakNoticeTracker: leakNoticeTracker,
            featureFlagsProvider: mockFeatureFlags
        )
        trackForMemoryLeaks(subject)
        return subject
    }

    /// Starts the VPN, then simulates a background/foreground cycle so rotation resumes on a new stream.
    private func startAndResumeRotation(_ subject: VPNManager) async throws {
        let rotationStarted = expectation(description: "Pass rotation started")
        mockGuardian.onPassRotation = { rotationStarted.fulfill() }
        try await subject.start(countryCode: nil)
        await fulfillment(of: [rotationStarted], timeout: 1)

        let rotationResumed = expectation(description: "Pass rotation resumed")
        mockGuardian.onPassRotation = { rotationResumed.fulfill() }
        subject.pauseRotation()
        subject.resumeRotation()
        await fulfillment(of: [rotationResumed], timeout: 1)
    }

    private func yieldResumedRotation(count: Int) async throws {
        let continuation = try XCTUnwrap(mockGuardian.laterRotations.last)
        let rotationsApplied = expectation(description: "Rotated passes applied")
        rotationsApplied.expectedFulfillmentCount = count
        mockProxyConfigurator.onApply = { rotationsApplied.fulfill() }

        for index in 0..<count {
            continuation.yield(makePass(token: "rotated-token-\(index)"))
        }
        await fulfillment(of: [rotationsApplied], timeout: 1)
    }

    private func assertStartThrows(_ subject: VPNManager,
                                   file: StaticString = #filePath,
                                   line: UInt = #line) async {
        do {
            try await subject.start(countryCode: nil)
            XCTFail("Expected start to throw", file: file, line: line)
        } catch {}
    }

    private func makeUsage(maxGB: Int64, remainingGB: Int64, reset: Date) -> VPNProxyUsage {
        let bytesPerGB: Int64 = 1 << 30
        return VPNProxyUsage(max: maxGB * bytesPerGB, remaining: remainingGB * bytesPerGB, reset: reset, unlimited: false)
    }

    private func makePass(token: String, expiresAt: Date = Date().addingTimeInterval(3600)) -> VPNProxyPass {
        return VPNProxyPass(
            bearerToken: token,
            notBefore: Date(),
            expiresAt: expiresAt,
            usage: VPNProxyUsage(max: 1_000, remaining: 1_000, reset: .distantFuture, unlimited: false)
        )
    }
}

@available(iOS 17.0, *)
private final class MockProxyConfigurator: ProxyConfigurator {
    var params: [(configs: [ProxyConfiguration], forcingSessionReset: Bool)] = []
    var onApply: (() -> Void)?

    func applyProxyConfigurations(_ configs: [ProxyConfiguration], forcingSessionReset: Bool) {
        params.append((configs, forcingSessionReset))
        onApply?()
    }
}

private final class MockVPNAuthCreator: VPNAuthCreating {
    var tokenProvider: VPNTokenProviding?
    var makeTokenProviderCalled = 0

    func makeTokenProvider(using prefs: Prefs) -> VPNTokenProviding? {
        makeTokenProviderCalled += 1
        return tokenProvider
    }

    func makeAuthService(using prefs: Prefs) -> VPNAuthenticating? {
        return nil
    }

    func makeProxyTokenService(using prefs: Prefs) -> VPNProxyTokenFetching? {
        return nil
    }
}
