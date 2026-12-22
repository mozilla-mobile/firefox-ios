// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ComponentLibrary
import Observation
import Shared
import UIKit

@available(iOS 17.0, *)
@MainActor
final class VPNOnboardingCoordinator: BaseCoordinator {
    private enum UX {
        static let sheetHeightRatio: CGFloat = 0.75
        static let dataLimitInGB = 5
    }

    static let sheetDetentIdentifier = UISheetPresentationController.Detent.Identifier("vpnOnboardingSheet")

    weak var parentCoordinator: ParentCoordinatorDelegate?
    private weak var sheet: OnboardingSheetViewController?

    override var isDismissible: Bool { false }

    private let windowUUID: WindowUUID
    private let tabManager: TabManager
    private let prefs: Prefs
    private let vpnManager: VPNRunnable
    private let telemetry: VPNClientTelemetry
    private let themeManager: ThemeManager
    private let featureFlagsProvider: FeatureFlagProviding
    private let traitCollectionProvider: () -> UITraitCollection
    private let onOpenURL: (URL) -> Void

    init(
        router: Router,
        windowUUID: WindowUUID,
        tabManager: TabManager,
        prefs: Prefs,
        vpnManager: VPNRunnable = AppContainer.shared.resolve(),
        telemetry: VPNClientTelemetry = DefaultVPNTelemetry(),
        themeManager: ThemeManager = AppContainer.shared.resolve(),
        featureFlagsProvider: FeatureFlagProviding = AppContainer.shared.resolve(),
        traitCollectionProvider: @escaping () -> UITraitCollection = { .current },
        onOpenURL: @escaping (URL) -> Void
    ) {
        self.windowUUID = windowUUID
        self.tabManager = tabManager
        self.prefs = prefs
        self.vpnManager = vpnManager
        self.telemetry = telemetry
        self.themeManager = themeManager
        self.featureFlagsProvider = featureFlagsProvider
        self.traitCollectionProvider = traitCollectionProvider
        self.onOpenURL = onOpenURL
        super.init(router: router)
    }

    func shouldShow() -> Bool {
        guard isEligible() else { return false }
        FxNimbus.shared.features.vpnFeature.recordExposure()
        return areFlagsEnabled()
    }

    private func isEligible() -> Bool {
        guard let selectedTab = tabManager.selectedTab, !selectedTab.isFxHomeTab,
              !vpnManager.isRunning, !vpnManager.isConnecting else { return false }
        return prefs.boolForKey(PrefsKeys.VPNSettings.onboardingSheetShown) != true
    }

    private func areFlagsEnabled() -> Bool {
        featureFlagsProvider.isEnabled(.vpnFeature) && featureFlagsProvider.isEnabled(.vpnOnboardingSheet)
    }

    func start() {
        guard shouldShow() else {
            finish()
            return
        }
        let controller = OnboardingSheetViewController(
            windowUUID: windowUUID,
            themeManager: themeManager,
            configuration: makeConfiguration(),
            onCTA: { [weak self] in
                self?.didTapCTA()
            },
            onLearnMore: { [weak self] in
                self?.didTapLearnMore()
            },
            onDismiss: { [weak self] in
                self?.didTapClose()
            }
        )
        sheet = controller
        controller.onDidDismiss = { [weak self] in
            self?.finish()
        }
        controller.onAppearanceReset = { [weak self] in
            self?.prefs.removeObjectForKey(PrefsKeys.VPNSettings.onboardingSheetShown)
        }
        controller.modalPresentationStyle = .formSheet
        if traitCollectionProvider().horizontalSizeClass != .regular {
            controller.sheetPresentationController?.detents = [
                .custom(identifier: Self.sheetDetentIdentifier) { context in
                    context.maximumDetentValue * UX.sheetHeightRatio
                }
            ]
        }

        // Only runs on swipe down, dismissing through the router drops the completion.
        router.present(controller, animated: true) { [weak self] in
            self?.telemetry.recordOnboardingCancelled()
        }
        prefs.setBool(true, forKey: PrefsKeys.VPNSettings.onboardingSheetShown)
        telemetry.recordOnboardingShown()
    }

    private func didTapCTA() {
        telemetry.recordOnboardingPrimaryButtonTapped()
        sheet?.isLoading = true
        observeConnection()
        store.dispatch(VPNModernAction.start, forWindowUUID: windowUUID)
    }

    private func observeConnection() {
        withObservationTracking {
            _ = vpnManager.isConnecting
        } onChange: { [weak self] in
            Task { @MainActor in self?.connectionDidChange() }
        }
    }

    /// Keeps observing while the sheet is open, so a retry from the VPN alert shows the loading state again.
    private func connectionDidChange() {
        guard let sheet else { return }
        guard vpnManager.isConnecting || !vpnManager.isRunning else { return dismiss() }
        sheet.isLoading = vpnManager.isConnecting
        observeConnection()
    }

    func dismiss() {
        router.dismiss(animated: true)
    }

    private func didTapLearnMore() {
        telemetry.recordOnboardingLearnMoreLinkTapped()
        if let url = VPNSettingsViewController.learnMoreURL {
            onOpenURL(url)
        }
        dismiss()
    }

    private func didTapClose() {
        telemetry.recordOnboardingCancelled()
        dismiss()
    }

    private func makeConfiguration() -> OnboardingSheetConfiguration {
        let appName = AppName.shortName.rawValue
        return OnboardingSheetConfiguration(
            heroImageName: StandardImageIdentifiers.Large.globe,
            heroGradient: .accent,
            title: String(format: .VPN.Onboarding.Title, appName),
            description: .VPN.Onboarding.Subheading,
            rows: [
                OnboardingSheetRow(
                    imageName: StandardImageIdentifiers.ExtraLarge.wifi,
                    title: .VPN.Onboarding.WifiSubheading,
                    subtitle: String(format: .VPN.Onboarding.WifiBody, appName)
                ),
                OnboardingSheetRow(
                    imageName: StandardImageIdentifiers.ExtraLarge.checkmarkBadge,
                    title: String(format: .VPN.Onboarding.LimitSubheading, String(UX.dataLimitInGB)),
                    subtitle: .VPN.Onboarding.LimitBody
                )
            ],
            learnMoreTitle: .VPN.Settings.LearnMore,
            ctaTitle: .VPN.Onboarding.TurnOnVPNButton,
            closeAccessibilityLabel: .CloseButtonTitle,
            ctaAccessibilityIdentifier: AccessibilityIdentifiers.VPNOnboardingSheet.ctaButton,
            learnMoreAccessibilityIdentifier: AccessibilityIdentifiers.VPNOnboardingSheet.learnMoreButton,
            closeAccessibilityIdentifier: AccessibilityIdentifiers.VPNOnboardingSheet.closeButton
        )
    }

    private func finish() {
        parentCoordinator?.didFinish(from: self)
    }
}

extension OnboardingSheetViewController: PreventsDismissal {
    func resetAppearance() {
        onAppearanceReset?()
    }
}
