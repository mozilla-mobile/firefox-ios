// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common
import Shared

/// Tracks the install count and last seen date.
/// Keychain history survives reinstalls
@MainActor
final class InstallationTelemetryService {
    static let installationTelemetryServiceUserDefaultsPrefix = "installationTelemetry"

    private let history: InstallationHistoryStoring
    private let telemetry: InstallationTelemetry
    private let profilePrefs: Prefs
    private let featureFlagsProvider: FeatureFlagProviding
    private let dateProvider: DateProvider
    private let installationPrefs: Prefs
    private let receiptReader: AppStoreReceiptReading
    private let logger: Logger
    private var isUpdating = false
    private var hasProcessedInstallation: Bool {
        installationPrefs.boolForKey(PrefsKeys.installationProcessedKey) == true
    }
    private var canCollectTelemetry: Bool {
        featureFlagsProvider.isEnabled(.checkForReinstalls) &&
        profilePrefs.boolForKey(PrefsKeys.TermsOfUseAccepted) == true &&
        (profilePrefs.boolForKey(AppConstants.prefSendUsageData) == true)
    }

    init(
        profilePrefs: Prefs,
        installationPrefs: Prefs = NSUserDefaultsPrefs(
            prefix: installationTelemetryServiceUserDefaultsPrefix,
            userDefaults: .standard
        ),
        history: InstallationHistoryStoring = InstallationHistoryStore(),
        telemetry: InstallationTelemetry = InstallationTelemetry(),
        featureFlagsProvider: FeatureFlagProviding = AppContainer.shared.resolve(),
        dateProvider: DateProvider = SystemDateProvider(),
        receiptReader: AppStoreReceiptReading = AppStoreReceiptReader(),
        logger: Logger = DefaultLogger.shared
    ) {
        self.installationPrefs = installationPrefs
        self.history = history
        self.telemetry = telemetry
        self.profilePrefs = profilePrefs
        self.featureFlagsProvider = featureFlagsProvider
        self.dateProvider = dateProvider
        self.receiptReader = receiptReader
        self.logger = logger
        initializeProcessingState()
    }

    /// Marks existing users as processed so enabling this feature does not count them as new installations.
    private func initializeProcessingState() {
        guard featureFlagsProvider.isEnabled(.checkForReinstalls),
            installationPrefs.boolForKey(PrefsKeys.installationProcessedKey) == nil
        else { return }

        let hasSeenIntro = profilePrefs.intForKey(PrefsKeys.IntroSeen) != nil
        installationPrefs.setBool(hasSeenIntro, forKey: PrefsKeys.installationProcessedKey)
    }

    func update() {
        guard !AppConstants.isRunningUnitTest else { return }
        Task {
            do {
                try await updateInstallationHistory()
            } catch {
                logger.log("Could not update installation history",
                           level: hasProcessedInstallation ? .warning : .fatal,
                           category: .telemetry,
                           description: error.localizedDescription)
            }
        }
    }

    func updateInstallationHistory() async throws {
        guard canCollectTelemetry, !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }

        initializeProcessingState()

        await recordAppStoreReceiptTelemetry()

        let currentHistory = try history.load()
        let updatedHistory: InstallationHistory
        if !hasProcessedInstallation {
            updatedHistory = processNewInstallation(currentHistory: currentHistory)
        } else {
            updatedHistory = refreshLastSeenDate(currentHistory)
        }

        try saveInstallationHistory(updatedHistory)
    }

    private func recordAppStoreReceiptTelemetry() async {
        let receiptExists = receiptReader.receiptExists

        do {
            if receiptExists,
               !hasProcessedInstallation,
               let originalAppVersion = try await receiptReader.originalAppVersion() {
                telemetry.recordOriginalAppVersion(originalAppVersion)
            }
        } catch {
            logger.log("Could not read original app version", level: .warning, category: .telemetry)
        }

        telemetry.recordAppStoreReceiptExists(receiptExists)
    }

    /// Prepares history for a new installation with an updated count and last-seen date.
    private func historyForNewInstallation(_ currentHistory: InstallationHistoryState) -> InstallationHistory {
        switch currentHistory {
        case .missing, .corrupt:
            return InstallationHistory(
                installCounter: 1,
                lastSeenDate: dateProvider.now()
            )

        case .valid(let currentInstallHistory):
            let currentCounter = currentInstallHistory.installCounter
            var nextCounter = currentCounter
            if currentCounter < UInt64.max {
                nextCounter += 1
            }

            return InstallationHistory(installCounter: nextCounter,
                                       lastSeenDate: dateProvider.now())
        }
    }

    private func processNewInstallation(currentHistory: InstallationHistoryState) -> InstallationHistory {
        let installationHistory = historyForNewInstallation(currentHistory)

        var previousLastSeenDate: Date?
        if case .valid(let history) = currentHistory {
            previousLastSeenDate = history.lastSeenDate
        }
        telemetry.recordInstallationHistory(count: installationHistory.installCounter, lastSeenDate: previousLastSeenDate)
        return installationHistory
    }

    private func saveInstallationHistory(_ installationHistory: InstallationHistory) throws {
        try history.save(installationHistory)
        if !hasProcessedInstallation {
            telemetry.submit()
            installationPrefs.setBool(true, forKey: PrefsKeys.installationProcessedKey)
        }
    }

    /// Updates the last seen date on later foregrounds, keeping the same install count.
    private func refreshLastSeenDate(_ historyState: InstallationHistoryState) -> InstallationHistory {
        let counter: UInt64
        switch historyState {
        case .missing, .corrupt:
            counter = 1
        case .valid(let history):
            counter = history.installCounter
        }
        return InstallationHistory(installCounter: counter, lastSeenDate: dateProvider.now())
    }
}
