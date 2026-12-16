// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/
@testable import Client

import XCTest
import Common
import Shared
import Sync
import UIKit

@MainActor
class SyncContentSettingsViewControllerTests: XCTestCase {
    private var featureFlags: MockNimbusFeatureFlags!
    var profile: MockProfile!
    var syncContentSettingsVC: SyncContentSettingsViewController?
    let windowUUID: WindowUUID = .XCTestDefaultUUID

    override func setUp() async throws {
        try await super.setUp()
        featureFlags = MockNimbusFeatureFlags()
        DependencyHelperMock().bootstrapDependencies(injectedFeatureFlagProvider: featureFlags)
        profile = makeProfile()
        syncContentSettingsVC = SyncContentSettingsViewController(windowUUID: windowUUID)
        syncContentSettingsVC?.profile = profile
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        featureFlags = nil
        profile = nil
        syncContentSettingsVC = nil
        try await super.tearDown()
    }

    func test_disconnectSetting_withUpdatedStringsEnabled_usesNewButtonTitle() throws {
        featureFlags.enabledFlags = [.perDeviceSync]
        let settings = try XCTUnwrap(syncContentSettingsVC)
        let subject = DisconnectSetting(settings: settings)

        XCTAssertEqual(subject.title?.string, String.Settings.Disconnect.ButtonTitle)
    }

    func test_disconnectSetting_withUpdatedStringsDisabled_usesExistingButtonTitle() throws {
        let settings = try XCTUnwrap(syncContentSettingsVC)
        let subject = DisconnectSetting(settings: settings)

        XCTAssertEqual(subject.title?.string, String.SettingsDisconnectSyncButton)
    }

    func test_disconnectSetting_withUpdatedStringsEnabled_presentsNewModalCopy() throws {
        featureFlags.enabledFlags = [.perDeviceSync]
        let settings = try XCTUnwrap(syncContentSettingsVC)
        let subject = DisconnectSetting(settings: settings)
        let navigationController = DisconnectNavigationControllerSpy()

        subject.onClick(navigationController)

        let alert = try XCTUnwrap(navigationController.presentedAlert)
        XCTAssertEqual(alert.title, String.Settings.Disconnect.AlertTitle)
        XCTAssertEqual(alert.message, String(format: .Settings.Disconnect.AlertBody, AppName.shortName.rawValue))
        XCTAssertEqual(alert.actions.first?.title, String.SettingsDisconnectCancelAction)
        XCTAssertEqual(alert.actions.last?.title, String.SettingsDisconnectDestructiveAction)
        XCTAssertEqual(alert.actions.last?.style, .destructive)
    }

    func test_disconnectSetting_withUpdatedStringsDisabled_presentsExistingModalCopy() throws {
        let settings = try XCTUnwrap(syncContentSettingsVC)
        let subject = DisconnectSetting(settings: settings)
        let navigationController = DisconnectNavigationControllerSpy()

        subject.onClick(navigationController)

        let alert = try XCTUnwrap(navigationController.presentedAlert)
        XCTAssertEqual(alert.title, String.SettingsDisconnectSyncAlertTitle)
        XCTAssertEqual(alert.message, String.SettingsDisconnectSyncAlertBody)
    }

    func test_syncContentSettingsViewController_doesNotLeak_whenGeneratedSettingsAreStored() {
        let subject = SyncContentSettingsViewController(windowUUID: windowUUID)
        subject.profile = profile
        trackForMemoryLeaks(subject)
        // Mirrors viewWillAppear(_:), which retains the generated settings on the controller.
        subject.settings = subject.generateSettings()
    }

    func test_syncContentSettingsViewController_generateSettingsCount() {
        let settingSections = syncContentSettingsVC?.generateSettings()
        // Count should be 4 as the sections contains
        // - manageSection [0]
        // - enginesSection [1]
        // - deviceNameSection [2]
        // - disconnectSection [3]
        XCTAssertEqual(settingSections?.count, 4)
    }

    func test_syncContentSettingsViewController_engineSectionForSettings() {
        let settingSections = syncContentSettingsVC?.generateSettings()
        let engineSectionChildren = settingSections?[1].children
        // Count for engine section children should be 5
        // as the sub engine section contains
        // bookmarks
        // history
        // tabs
        // passwords
        // credit cards
        XCTAssertEqual(engineSectionChildren?.count, 6)
    }

    // MARK: - Per-device sync telemetry

    func test_engineToggled_perDeviceSyncDisabled_doesNotReportTelemetry() throws {
        let subject = try XCTUnwrap(syncContentSettingsVC)
        let syncManager = try syncManagerSpy()

        subject.engineSettingChanged(.bookmarks)(false)

        XCTAssertEqual(syncManager.reportEngineToggledTelemetryCalled, 0)
    }

    func test_engineToggled_perDeviceSyncEnabled_allPrefsSet_reportsCount() throws {
        profile.prefs.setBool(true, forKey: PrefsKeys.PerDeviceSyncEnabled)
        setAllEnginePrefs(enabled: true)
        profile.prefs.setBool(false, forKey: "sync.engine.bookmarks.enabled")
        let subject = try XCTUnwrap(syncContentSettingsVC)
        let syncManager = try syncManagerSpy()

        subject.engineSettingChanged(.bookmarks)(false)

        XCTAssertEqual(syncManager.reportEngineToggledTelemetryCalled, 1)
        let event = try XCTUnwrap(syncManager.lastEngineToggled)
        XCTAssertEqual(event.engine, "bookmarks")
        XCTAssertFalse(event.enabled)
        XCTAssertEqual(event.enabledCount, 5)
    }

    func test_engineToggled_perDeviceSyncEnabled_somePrefsUnset_reportsNilCount() throws {
        profile.prefs.setBool(true, forKey: PrefsKeys.PerDeviceSyncEnabled)
        profile.prefs.setBool(true, forKey: "sync.engine.tabs.enabled")
        let subject = try XCTUnwrap(syncContentSettingsVC)
        let syncManager = try syncManagerSpy()

        subject.engineSettingChanged(.tabs)(true)

        XCTAssertEqual(syncManager.reportEngineToggledTelemetryCalled, 1)
        let event = try XCTUnwrap(syncManager.lastEngineToggled)
        XCTAssertEqual(event.engine, "tabs")
        XCTAssertTrue(event.enabled)
        XCTAssertNil(event.enabledCount)
    }

    func test_viewWillDisappear_withChangedEngines_passesPerDeviceSyncFlag() throws {
        profile.prefs.setBool(true, forKey: PrefsKeys.PerDeviceSyncEnabled)
        let subject = try XCTUnwrap(syncContentSettingsVC)
        let syncManager = try syncManagerSpy()
        subject.engineSettingChanged(.history)(false)

        subject.viewWillDisappear(false)

        XCTAssertEqual(syncManager.syncPostSyncSettingsChangeCalled, 1)
        XCTAssertEqual(syncManager.lastPerDeviceSyncEnabled, true)
    }

    func test_viewWillDisappear_withoutChangedEngines_doesNotSync() throws {
        let subject = try XCTUnwrap(syncContentSettingsVC)
        let syncManager = try syncManagerSpy()

        subject.viewWillDisappear(false)

        XCTAssertEqual(syncManager.syncPostSyncSettingsChangeCalled, 0)
    }

    // MARK: - Helpers

    private func syncManagerSpy() throws -> ClientSyncManagerSpy {
        return try XCTUnwrap(profile.syncManager as? ClientSyncManagerSpy)
    }

    private func setAllEnginePrefs(enabled: Bool) {
        RustSyncManagerAPI.TogglableEngine.allCases.forEach {
            profile.prefs.setBool(enabled, forKey: "sync.engine.\($0.rawValue).enabled")
        }
    }
}

private final class DisconnectNavigationControllerSpy: UINavigationController {
    private(set) var presentedAlert: UIAlertController?

    override func present(_ viewControllerToPresent: UIViewController,
                          animated flag: Bool,
                          completion: (() -> Void)? = nil) {
        presentedAlert = viewControllerToPresent as? UIAlertController
    }
}
