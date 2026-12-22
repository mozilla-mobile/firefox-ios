// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/
@testable import Client

import XCTest
import Common
import Glean
import Shared
import Sync
import UIKit

@MainActor
class SyncContentSettingsViewControllerTests: XCTestCase {
    private var featureFlags: MockNimbusFeatureFlags!
    private var gleanWrapper: MockGleanWrapper!
    var profile: MockProfile!
    var syncContentSettingsVC: SyncContentSettingsViewController?
    let windowUUID: WindowUUID = .XCTestDefaultUUID

    override func setUp() async throws {
        try await super.setUp()
        featureFlags = MockNimbusFeatureFlags()
        gleanWrapper = MockGleanWrapper()
        DependencyHelperMock().bootstrapDependencies(injectedFeatureFlagProvider: featureFlags)
        profile = makeProfile()
        syncContentSettingsVC = SyncContentSettingsViewController(
            windowUUID: windowUUID,
            syncUpdateBannerTelemetry: SyncUpdateBannerTelemetry(gleanWrapper: gleanWrapper)
        )
        syncContentSettingsVC?.profile = profile
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        featureFlags = nil
        profile = nil
        syncContentSettingsVC = nil
        gleanWrapper = nil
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
        profile.prefs.setBool(true, forKey: PrefsKeys.PerDeviceSyncEnabled)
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

    // MARK: - Sync update banner

    func testSyncUpdateBanner_whenPerDeviceSyncIsDisabled_startsWithManageAccount() throws {
        profile.prefs.setBool(false, forKey: PrefsKeys.PerDeviceSyncEnabled)
        let subject = try XCTUnwrap(syncContentSettingsVC)

        XCTAssertTrue(subject.generateSettings().first?.children.first is ManageFxAccountSetting)
        XCTAssertTrue(gleanWrapper.savedEvents.isEmpty)
    }

    func testSyncUpdateBanner_recordsOneImpressionWhenDisplayed() throws {
        let subject = try XCTUnwrap(syncContentSettingsVC)
        let banner = try makeBannerCell(in: subject)
        let indexPath = IndexPath(row: 0, section: 0)
        XCTAssertTrue(subject.settings[1].children.first is ManageFxAccountSetting)
        XCTAssertTrue(gleanWrapper.savedEvents.isEmpty)

        subject.tableView(subject.tableView, willDisplay: banner, forRowAt: indexPath)
        subject.applyTheme()
        subject.tableView(subject.tableView, willDisplay: banner, forRowAt: indexPath)

        let events = gleanWrapper.savedEvents.compactMap { $0 as? EventMetricType<NoExtras> }
        XCTAssertEqual(events.count, 1)
        XCTAssert(events.first === GleanMetrics.SyncSettings.cwtsUpgradeNoticeShown)
    }

    func testSyncUpdateBanner_whenClosed_recordsDismissalAndStaysHidden() throws {
        let subject = try XCTUnwrap(syncContentSettingsVC)
        let banner = try makeBannerCell(in: subject)
        let closeButton = try button(
            in: banner, identifier: AccessibilityIdentifiers.Settings.FirefoxAccount.syncUpdateBannerClose
        )
        let sectionCount = subject.tableView.numberOfSections

        closeButton.sendActions(for: .touchUpInside)

        XCTAssertEqual(profile.prefs.boolForKey(PrefsKeys.perDeviceSyncBannerDismissed), true)
        XCTAssertEqual(subject.tableView.numberOfSections, sectionCount - 1)
        XCTAssertTrue(subject.settings.first?.children.first is ManageFxAccountSetting)
        let reopened = SyncContentSettingsViewController(windowUUID: windowUUID)
        reopened.profile = profile
        XCTAssertTrue(reopened.generateSettings().first?.children.first is ManageFxAccountSetting)
        let events = gleanWrapper.savedEvents.compactMap { $0 as? EventMetricType<NoExtras> }
        XCTAssertEqual(events.count, 1)
        XCTAssert(events.first === GleanMetrics.SyncSettings.cwtsUpgradeNoticeDismissed)
    }

    func testSyncUpdateBanner_whenLearnMoreIsTapped_opensArticleFromEachEntryPoint() throws {
        for referringPage: ReferringPage in [.settings, .appMenu] {
            let subject = SyncContentSettingsViewController(
                windowUUID: windowUUID,
                referringPage: referringPage,
                syncUpdateBannerTelemetry: SyncUpdateBannerTelemetry(gleanWrapper: gleanWrapper)
            )
            subject.profile = profile
            let navigationController = SettingsContentNavigationControllerSpy(rootViewController: subject)
            let banner = try makeBannerCell(in: subject)
            let textView = try message(in: banner)
            let body = String.Settings.Sync.UpdateBanner.Body + " "
            let learnMore = String.Settings.Sync.UpdateBanner.LearnMore
            XCTAssertEqual(textView.attributedText.string, body + learnMore)
            let linkRange = NSRange(location: body.utf16.count, length: learnMore.utf16.count)
            let url = try XCTUnwrap(textView.attributedText.attribute(.link, at: linkRange.location, effectiveRange: nil)
                                   as? URL)

            XCTAssertFalse(banner.textView(
                textView, shouldInteractWith: url, in: linkRange, interaction: .invokeDefaultAction
            ))

            let article = try XCTUnwrap(navigationController.openedArticle)
            XCTAssertEqual(article.url, SupportUtils.URLForSyncUpdateLearnMore())
            XCTAssertEqual(article.shouldUsePrivateOverride, referringPage == .settings)
            XCTAssertNil(profile.prefs.boolForKey(PrefsKeys.perDeviceSyncBannerDismissed))
            XCTAssertTrue(subject.generateSettings().first?.children.first is SyncUpdateBannerSetting)
        }

        let events = gleanWrapper.savedEvents.compactMap { $0 as? EventMetricType<NoExtras> }
        XCTAssertEqual(events.count, 2)
        XCTAssertTrue(events.allSatisfy { $0 === GleanMetrics.SyncSettings.cwtsUpgradeNoticeLinkTapped })
    }

    func testSyncUpdateLearnMoreURL_includesLocaleAndInProductParameters() throws {
        let url = try XCTUnwrap(SupportUtils.URLForSyncUpdateLearnMore(locale: "fr"))
        XCTAssertEqual(url.host, "support.mozilla.org")
        XCTAssertEqual(url.path, "/fr/kb/how-sync-choices-work-across-your-devices")
        XCTAssertEqual(url.query, "as=u&utm_source=inproduct")
    }

    func testSyncUpdateBanner_afterReuseAndThemeChange_preservesLearnMoreLink() throws {
        let banner = SyncUpdateBannerCell(style: .default, reuseIdentifier: nil)
        banner.applyTheme(theme: LightTheme())
        banner.prepareForReuse()
        let theme = DarkTheme()
        banner.applyTheme(theme: theme)

        let textView = try message(in: banner)
        XCTAssertTrue(textView.isDescendant(of: banner.contentView))
        XCTAssertEqual(textView.textColor, theme.colors.textSecondary)
        XCTAssertEqual(textView.linkTextAttributes[.foregroundColor] as? UIColor, theme.colors.textAccent)
        let linkStart = String.Settings.Sync.UpdateBanner.Body.utf16.count + 1
        let link = textView.attributedText.attribute(.link, at: linkStart, effectiveRange: nil) as? URL
        XCTAssertEqual(link, SupportUtils.URLForSyncUpdateLearnMore())
    }

    func testSyncUpdateBanner_atLargeRightToLeftTextSize_keepsBothActionsWithinCell() throws {
        let subject = try XCTUnwrap(syncContentSettingsVC)
        let banner = try makeBannerCell(in: subject)
        banner.semanticContentAttribute = .forceRightToLeft
        if #available(iOS 17, *) {
            banner.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        }

        let width: CGFloat = 320
        banner.bounds.size.width = width
        let size = banner.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        banner.bounds.size.height = size.height
        banner.layoutIfNeeded()

        let textView = try message(in: banner)
        let textFrame = banner.convert(textView.bounds, from: textView)
        XCTAssertGreaterThan(textFrame.height, 0)
        XCTAssertTrue(banner.bounds.contains(textFrame))

        let closeButton = try button(
            in: banner, identifier: AccessibilityIdentifiers.Settings.FirefoxAccount.syncUpdateBannerClose
        )
        let closeFrame = banner.convert(closeButton.bounds, from: closeButton)
        XCTAssertGreaterThanOrEqual(closeFrame.width, 44)
        XCTAssertGreaterThanOrEqual(closeFrame.height, 44)
        XCTAssertTrue(banner.bounds.contains(closeFrame))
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

    private func message(in cell: SyncUpdateBannerCell) throws -> UITextView {
        let identifier = AccessibilityIdentifiers.Settings.FirefoxAccount.syncUpdateBannerLearnMore
        let textViews = cell.accessibilityElements?.compactMap { $0 as? UITextView }
        return try XCTUnwrap(textViews?.first { $0.accessibilityIdentifier == identifier })
    }

    private func makeBannerCell(in subject: SyncContentSettingsViewController) throws -> SyncUpdateBannerCell {
        profile.prefs.setBool(true, forKey: PrefsKeys.PerDeviceSyncEnabled)
        subject.loadViewIfNeeded()
        subject.settings = subject.generateSettings()
        subject.tableView.reloadData()
        let cell = subject.tableView(subject.tableView, cellForRowAt: IndexPath(row: 0, section: 0))
        return try XCTUnwrap(cell as? SyncUpdateBannerCell)
    }

    private func button(in cell: SyncUpdateBannerCell, identifier: String) throws -> UIButton {
        let buttons = cell.accessibilityElements?.compactMap { $0 as? UIButton }
        return try XCTUnwrap(buttons?.first { $0.accessibilityIdentifier == identifier })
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

private final class SettingsContentNavigationControllerSpy: UINavigationController {
    private(set) var openedArticle: SettingsContentViewController?

    override func pushViewController(_ viewController: UIViewController, animated: Bool) {
        if let article = viewController as? SettingsContentViewController {
            openedArticle = article
        } else {
            super.pushViewController(viewController, animated: animated)
        }
    }
}
