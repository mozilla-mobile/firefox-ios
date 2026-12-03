// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

/// Tests telemetry sent during a first launch of a fresh install of the app.
class InstallationTelemetryTests: TelemetryTestCase {
    private var onboardingScreen: OnboardingScreen!

    override func setUp() async throws {
        launchArguments = [
            LaunchArguments.ClearProfile,
            LaunchArguments.DisableAnimations,
            LaunchArguments.ResetDefaultBrowserStatus
        ]
        try await super.setUp()
        onboardingScreen = OnboardingScreen(app: app, flowType: .modernKit)
    }

    override func tearDown() async throws {
        app.terminate()
        try await super.tearDown()
    }

    func testInstallationPingRecordsInstallCounterAfterTermsOfUseAccepted() throws {
        onboardingScreen.handleTermsOfService()

        let installationPing = try XCTUnwrap(telemetry.assertPingSent(GleanPingName.installation))
        let installCounter = try XCTUnwrap(
            installationPing.quantity("installation.install_counter"),
            "installation.install_counter missing from the installation ping. Metrics: \(installationPing.metrics)"
        )
        XCTAssertGreaterThanOrEqual(installCounter, 1)
    }
}
