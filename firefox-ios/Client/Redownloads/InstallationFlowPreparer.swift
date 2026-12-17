// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common
import Shared

#if MOZ_CHANNEL_beta || MOZ_CHANNEL_developer
/// Sets up the next launch to run the installation flow again, for the debug setting and UI tests.
@MainActor
struct InstallationFlowPreparer {
    enum Flow {
        /// Clears the installation history, so the next launch counts as a first install.
        case newInstallation
        /// Keeps the installation history, so the next launch counts as a reinstall and increments the counter.
        case reinstall
    }

    enum PreparationError: Error, Equatable {
        /// A reinstall needs valid history, created by an earlier installation flow.
        case historyMissing
    }

    private let historyStore: InstallationHistoryStoring
    private let installationPrefs: Prefs

    init(
        historyStore: InstallationHistoryStoring = InstallationHistoryStore(),
        installationPrefs: Prefs = NSUserDefaultsPrefs(
            prefix: InstallationTelemetryService.installationTelemetryServiceUserDefaultsPrefix,
            userDefaults: .standard
        )
    ) {
        self.historyStore = historyStore
        self.installationPrefs = installationPrefs
    }

    /// Prepares the app installation history for the given flow.
    /// - Throws: `PreparationError.historyMissing` for a reinstall without valid history, or a keychain reset error.
    func prepare(_ flow: Flow) throws {
        switch flow {
        case .newInstallation:
            try historyStore.resetForTesting()
        case .reinstall:
            guard case .valid = try historyStore.load() else {
                throw PreparationError.historyMissing
            }
        }
        installationPrefs.setBool(false, forKey: PrefsKeys.installationProcessedKey)
    }
}
#endif
