// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import XCTest

/// Tests the installation telemetry sent once the Terms of Service are accepted on a fresh install, a reinstall,
/// or a launch of an installation that was already processed.
///
/// The installation telemetry logic is as follows:
/// - Fresh install on a device, first launch, sends the installation ping with the counter at 1
/// - Reinstall on a device, first launch, sends the installation ping with the counter at 2 and a last seen date
/// - Subsequent launches of the app on the device should send no installation ping (but increment the last seen date)
class InstallationTelemetryUITests: TelemetryTestCase {
    private let installCounterMetric = "installation.install_counter"
    private let lastSeenDateMetric = "installation.last_seen_date"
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

    /// Sets the launch arguments without launching, so each test picks its installation flow with `launchApp`.
    override func setUpApp() {
        setUpLaunchArguments()
    }

    override func tearDown() async throws {
        app.terminate()
        try await super.tearDown()
    }

    // Telemetry
    func testInstallationPing_recordsInstallCounterFirstInstall_recordsInstallCounterAndDateOnReinstall() throws {
        let firstInstallStart = Date()

        // Simulate first-ever install this device
        launchApp(installationFlow: LaunchArguments.ResetInstallationHistory)
        onboardingScreen.handleTermsOfService()

        let firstPing = try XCTUnwrap(telemetry.assertPingSent(GleanPingName.installation))
        XCTAssertEqual(firstPing.quantity(installCounterMetric), 1, "Metrics: \(firstPing.metrics)")
        XCTAssertNil(firstPing.datetime(lastSeenDateMetric), "Metrics: \(firstPing.metrics)")

        // Simulate a second install (i.e. reinstall) on this device
        let reinstallMark = telemetry.mark()
        launchApp(installationFlow: LaunchArguments.SimulateReinstall)
        onboardingScreen.handleTermsOfService()

        let secondPing = try XCTUnwrap(telemetry.assertPingSent(GleanPingName.installation, since: reinstallMark))
        XCTAssertEqual(secondPing.quantity(installCounterMetric), 2, "Metrics: \(secondPing.metrics)")
        let lastSeenDate = try XCTUnwrap(
            secondPing.datetime(lastSeenDateMetric),
            "\(lastSeenDateMetric) missing from the reinstall's installation ping. Metrics: \(secondPing.metrics)"
        )

        // Check that the install date is somewhere between [first install, now] as the app should have recorded it at
        // the first-time install launch.
        XCTAssertGreaterThanOrEqual(lastSeenDate, firstInstallStart, "Last seen date predates the fresh install")
        XCTAssertLessThanOrEqual(lastSeenDate, Date(), "Last seen date is in the future")
    }

    // Telemetry
    func testInstallationPingNotSent_ForPreviouslyProcessedInstallations() {
        // Simulate first-ever install this device
        launchApp(installationFlow: LaunchArguments.ResetInstallationHistory)
        onboardingScreen.handleTermsOfService()
        telemetry.assertPingSent(GleanPingName.installation)

        // Relaunch the app (second launch on same install)
        let relaunchMark = telemetry.mark()
        launchApp(installationFlow: nil)
        onboardingScreen.handleTermsOfService()

        telemetry.assertPingNotSent(GleanPingName.installation, since: relaunchMark, within: 5)
    }

    /// Launches the app, or relaunches it if it's already running.
    private func launchApp(installationFlow: String?) {
        if app.state != .notRunning {
            app.terminate()
            _ = app.wait(for: .notRunning, timeout: TIMEOUT)
        }
        // Make sure we launch the app with the given installation flow only
        app.launchArguments = app.launchArguments.filter {
            $0 != LaunchArguments.ResetInstallationHistory && $0 != LaunchArguments.SimulateReinstall
        } + [installationFlow]
            .compactMap { $0 }

        app.launch()
        mozWaitForElementToExist(app.windows.otherElements.firstMatch)
    }
}
