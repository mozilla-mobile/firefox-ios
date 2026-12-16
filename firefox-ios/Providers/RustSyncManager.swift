// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import Storage
import Sync
import AuthenticationServices
import Common

import class Account.RustFirefoxAccounts
import enum MozillaAppServices.OAuthScope
import enum MozillaAppServices.ServiceStatus
import enum MozillaAppServices.SyncEngineSelection
import enum MozillaAppServices.SyncReason
import struct MozillaAppServices.DeviceSettings
import struct MozillaAppServices.SyncAuthInfo
import struct MozillaAppServices.SyncParams
import struct MozillaAppServices.SyncResult
import struct MozillaAppServices.Device
import struct MozillaAppServices.ScopedKey
import struct MozillaAppServices.AccessTokenInfo
import class MozillaAppServices.FxAccountManager
import struct MozillaAppServices.DeviceConfig

// Extends NSObject so we can use timers.
// TODO: FXIOS-14225 - RustSyncManager shouldn't be @unchecked Sendable
public class RustSyncManager: NSObject, SyncManager, @unchecked Sendable {
    // We shouldn't live beyond our containing BrowserProfile, either in the main app
    // or in an extension.
    // But it's possible that we'll finish a side-effect sync after we've ditched the
    // profile as a whole, so we hold on to our Prefs, potentially for a little while
    // longer. This is safe as a strong reference, because there's no cycle.
    private weak var profile: BrowserProfile?
    private let logins: SyncLoginProvider
    private let autofill: SyncAutofillProvider
    private let places: SyncPlacesProvider
    private let tabs: SyncTabsProvider
    private let prefs: Prefs
    private var syncTimer: Timer?
    private var backgrounded = true
    private let logger: Logger
    private let fxaDeclinedEngines = "fxa.cwts.declinedSyncEngines"
    private var notificationCenter: NotificationProtocol
    private var syncBackOffTimer: Timer?
    private let syncBackOffDelay = 180.0 // 3 Minutes

    let fifteenMinutesInterval = TimeInterval(60 * 15)

    public var lastSyncFinishTime: Timestamp? {
        get {
            return prefs.timestampForKey(PrefsKeys.KeyLastSyncFinishTime)
        }

        set(value) {
            if let value = value {
                prefs.setTimestamp(value,
                                   forKey: PrefsKeys.KeyLastSyncFinishTime)
            } else {
                prefs.removeObjectForKey(PrefsKeys.KeyLastSyncFinishTime)
            }
        }
    }

    lazy var syncManagerAPI = RustSyncManagerAPI(logger: logger, dispatchQueue: DispatchQueue.global())

    public var isSyncing: Bool {
        return syncDisplayState != nil && syncDisplayState! == .inProgress
    }

    public var syncDisplayState: SyncDisplayState?

    var prefsForSync: Prefs {
        return prefs.branch("sync")
    }

    init(profile: BrowserProfile,
         creditCardAutofillEnabled: Bool = false,
         logger: Logger = DefaultLogger.shared,
         logins: SyncLoginProvider? = nil,
         autofill: SyncAutofillProvider? = nil,
         places: SyncPlacesProvider? = nil,
         tabs: SyncTabsProvider? = nil,
         notificationCenter: NotificationProtocol = NotificationCenter.default) {
        self.profile = profile
        self.prefs = profile.prefs
        self.logger = logger
        self.notificationCenter = notificationCenter
        self.logins = logins ?? profile.logins
        self.autofill = autofill ?? profile.autofill
        self.places = places ?? profile.places
        self.tabs = tabs ?? profile.tabs

        super.init()
    }

    @objc
    func syncOnTimer() {
        syncEverything(why: .scheduled)
        profile?.pollCommands()
    }

    private func repeatingTimerAtInterval(
        _ interval: TimeInterval,
        selector: Selector
    ) -> Timer {
        return Timer.scheduledTimer(timeInterval: interval,
                                    target: self,
                                    selector: selector,
                                    userInfo: nil,
                                    repeats: true)
    }

    func syncEverythingSoon() {
        doInBackgroundAfter(SyncConstants.SyncOnForegroundAfterMillis) {
            self.logger.log("Running delayed startup sync.",
                            level: .debug,
                            category: .sync)
            self.syncEverything(why: .startup)
        }
    }

    private func beginTimedSyncs() {
        if syncTimer != nil {
            logger.log("Already running sync timer.",
                       level: .debug,
                       category: .sync)
            return
        }

        let interval = fifteenMinutesInterval
        let selector = #selector(syncOnTimer)
        logger.log("Starting sync timer.",
                   level: .info,
                   category: .sync)
        syncTimer = repeatingTimerAtInterval(interval, selector: selector)
    }

    /**
     * The caller is responsible for calling this on the same thread on which it called
     * beginTimedSyncs.
     */
    public func endTimedSyncs() {
        if let timer = syncTimer {
            logger.log("Stopping sync timer.",
                       level: .info,
                       category: .sync)
            syncTimer = nil
            timer.invalidate()
        }
    }

    public func applicationDidBecomeActive() {
        backgrounded = false
        setPreferenceForSignIn()
        guard let profile = profile, profile.hasSyncableAccount() else { return }
        beginTimedSyncs()

        // Sync now if it's been more than our threshold.
        let now = Date.now()
        let then = lastSyncFinishTime ?? 0
        guard now >= then else {
            logger.log("Time was modified since last sync.",
                       level: .debug,
                       category: .sync)
            syncEverythingSoon()
            return
        }
        let since = now - then
        logger.log("\(since)msec since last sync.",
                   level: .debug,
                   category: .sync)
        if since > SyncConstants.SyncOnForegroundMinimumDelayMillis {
            syncEverythingSoon()
        }
    }

    public func applicationDidEnterBackground() {
        backgrounded = true
    }

    private func setPreferenceForSignIn() {
        let signedInFxaAccountValue = profile?.prefs.boolForKey(PrefsKeys.Sync.signedInFxaAccount)
        // We only want to set the prefs if it has not been set (nil)
        // There is a case where a user has a syncable account, but returns
        // false so we check if nil here.
        guard signedInFxaAccountValue == nil else { return }
        let userHasSyncableAccount = profile?.hasSyncableAccount() ?? false
        profile?.prefs.setBool(userHasSyncableAccount, forKey: PrefsKeys.Sync.signedInFxaAccount)
    }

    private func resetUserSyncPreferences() {
        profile?.prefs.setBool(false, forKey: PrefsKeys.Sync.signedInFxaAccount)
        profile?.prefs.setInt(0, forKey: PrefsKeys.Sync.numberOfSyncedDevices)
    }

    private func beginSyncing() {
        syncDisplayState = .inProgress
        notifySyncing(notification: .ProfileDidStartSyncing)
        AppEventQueue.started(.profileSyncing)
    }

    private func resolveSyncState(result: SyncResult) -> SyncDisplayState {
        let hasSynced = !result.successful.isEmpty
        let status = result.status

        // This is similar to the old `SyncStatusResolver.resolveResults` call. If none of
        // the engines successfully synced and a network issue occurred we return `.bad`.
        // If none of the engines successfully synced and an auth error occurred we return
        // `.warning`. Otherwise we return `.good`.

        if !hasSynced && status == .authError {
            return .warning(message: .FirefoxSyncOfflineTitle)
        } else if !hasSynced && status == .networkError {
            return .bad(message: .FirefoxSyncOfflineTitle)
        } else {
            return .good
        }
    }

    private func endSyncing(_ result: SyncResult) {
        logger.log("Ending all syncs.",
                   level: .info,
                   category: .sync)

        syncDisplayState = resolveSyncState(result: result)

        if let syncState = syncDisplayState, syncState == .good {
            lastSyncFinishTime = Date.now()
        }

        if canSendUsageData() {
            self.syncManagerAPI.reportSyncTelemetry(syncResult: result) { _ in }
        } else {
            logger.log("Profile isn't sending usage data. Not sending sync status event.",
                       level: .debug,
                       category: .sync)
        }

        // Don't notify if we are performing a sync in the background. This prevents more
        // db access from happening
        if !backgrounded {
            notifySyncing(notification: .ProfileDidFinishSyncing)
            AppEventQueue.completed(.profileSyncing)
        }
    }

    func canSendUsageData() -> Bool {
        return profile?.prefs.boolForKey(AppConstants.prefSendUsageData) ?? true
    }

    private func notifySyncing(notification: Notification.Name) {
        notificationCenter.post(name: notification)
    }

    func doInBackgroundAfter(_ millis: Int64, _ block: @Sendable @escaping () -> Void) {
        let queue = DispatchQueue.global(qos: DispatchQoS.background.qosClass)
        queue.asyncAfter(
            deadline: DispatchTime.now() + DispatchTimeInterval.milliseconds(Int(millis)),
            execute: block)
    }

    public func onAddedAccount() -> Success {
        // Only sync if we're green lit. This makes sure that we don't sync unverified
        // accounts.
        guard let profile = profile, profile.hasSyncableAccount() else { return succeed() }
        setPreferenceForSignIn()
        beginTimedSyncs()
        return syncEverything(why: .enabledChange)
    }

    public func onRemovedAccount() -> Success {
        resetUserSyncPreferences()
        let clearPrefs: () -> Success = {
            withExtendedLifetime(self) {
                // Clear prefs after we're done clearing everything else -- just in case
                // one of them needs the prefs and we race. Clear regardless of success
                // or failure.

                // This will remove keys from the Keychain if they exist, as well
                // as wiping the Sync prefs.

                if let keyLabel = self
                    .prefsForSync
                    .branch("scratchpad")
                    .stringForKey("keyLabel") {
                        RustKeychain
                            .sharedClientAppContainerKeychain
                            .removeObject(key: keyLabel)
                }
                self.prefsForSync.clearAll()
            }
            return succeed()
        }
        self.syncManagerAPI.disconnect()
        return clearPrefs()
    }

    public func checkCreditCardEngineEnablement() -> Bool {
        let engine = RustSyncManagerAPI.TogglableEngine.creditcards.rawValue
        guard let declined = UserDefaults.standard.stringArray(forKey: fxaDeclinedEngines),
              !declined.isEmpty,
              declined.contains(engine)
        else {
            let engineEnabled = prefsForSync.boolForKey("engine.\(engine).enabled") ?? false
            return engineEnabled
        }
        return false
    }

    func hasEngineEnablementsSet() -> Bool {
        // checks whether the engine enablements for per-device syncs
        // have been set i.e. are either true or false and not nil
        return syncManagerAPI.rustTogglableEngines.allSatisfy {
            prefsForSync.boolForKey("engine.\($0.rawValue).enabled") != nil
        }
    }

    public func getEnabledEnginesForDevice() -> [String]? {
        guard hasEngineEnablementsSet() else { return nil }

        return syncManagerAPI.rustTogglableEngines
            .map(\.rawValue)
            .filter { prefsForSync.boolForKey("engine.\($0).enabled") ?? false }
    }

    public func getEngineEnablementChangesForAccount(withStateChange: Bool = true) -> [String: Bool] {
        var engineEnablements: [String: Bool] = [:]

        let engines = syncManagerAPI.rustTogglableEngines

        // We just created the account, the user went through the Choose What to Sync
        // screen on FxA.
        if let declined = UserDefaults.standard.stringArray(forKey: fxaDeclinedEngines) {
            engines.forEach { engineEnablements[$0.rawValue] = !declined.contains($0.rawValue) }
            if withStateChange {
                UserDefaults.standard.removeObject(forKey: fxaDeclinedEngines)
            }
        } else {
            // Bundle in authState the engines the user activated/disabled since the
            // last sync.
            engines.forEach { engine in
                let stateChangedPref = "engine.\(engine).enabledStateChanged"
                if prefsForSync.boolForKey(stateChangedPref) != nil,
                   let enabled = prefsForSync.boolForKey("engine.\(engine).enabled") {
                    engineEnablements[engine.rawValue] = enabled
                }
            }
        }

        if !engineEnablements.isEmpty {
            let enabled = engineEnablements.compactMap { $0.value ? $0.key : nil }
            logger.log("engines to enable: \(enabled)",
                       level: .info,
                       category: .sync)

            let disabled = engineEnablements.compactMap { !$0.value ? $0.key : nil }
            let msg = "engines to disable: \(disabled)"
            logger.log(msg,
                       level: .info,
                       category: .sync)
        }
        return engineEnablements
    }

    public struct ScopedKeyError: MaybeErrorType {
        public let description = "No key data found for scope."
    }

    public struct DeviceIdError: MaybeErrorType {
        public let description = "Failed to get deviceId."
    }

    public struct NoTokenServerURLError: MaybeErrorType {
        public let description = "Failed to get token server endpoint url."
    }

    func shouldSyncLogins(_ passwordEngineIncluded: Bool, completion: @escaping @Sendable (Bool) -> Void) {
        guard passwordEngineIncluded else {
            completion(false)
            return
        }
        if !(self.prefs.boolForKey(PrefsKeys.LoginsHaveBeenVerified) ?? false) {
            // We should only sync logins when the verification step has completed successfully.
            // Otherwise logins could exist in the database that can't be decrypted and would
            // prevent logins from syncing if they are not removed.

            self.logins.verifyLogins { successfullyVerified in
                self.prefs.setBool(successfullyVerified, forKey: PrefsKeys.LoginsHaveBeenVerified)
                completion(successfullyVerified)
            }
        } else {
            // Successful logins verification already occurred so login syncing can proceed
            completion(true)
        }
    }

    func shouldSyncCreditCards(_ creditCardEngineIncluded: Bool,
                               key: String?,
                               completion: @escaping @Sendable (Bool) -> Void) {
        guard creditCardEngineIncluded, key != nil else {
            completion(false)
            return
        }
        if !(self.prefs.boolForKey(PrefsKeys.CreditCardsHaveBeenVerified) ?? false) {
            // We should only sync credit cards when the verification step has completed
            // successfully. Otherwise records could exist in the database that can't be decrypted
            // and would prevent credit cards from syncing if they are not scrubbed.

            self.autofill.verifyCreditCards { successfullyVerified in
                self.prefs.setBool(successfullyVerified, forKey: PrefsKeys.CreditCardsHaveBeenVerified)
                completion(successfullyVerified)
            }
        } else {
            // Successful credit cards verification already occurred so credit card syncing can proceed
            completion(true)
        }
    }

    private func registerSyncEngines(engines: [RustSyncManagerAPI.TogglableEngine],
                                     loginKey: String?,
                                     creditCardKey: String?,
                                     completion: @escaping @Sendable (([String], [String: String])) -> Void) {
        let passwordEngineIncluded = engines.contains(.passwords)
        let creditCardEngineIncluded = engines.contains(.creditcards)
        self.shouldSyncLogins(passwordEngineIncluded) { syncLogins in
            self.shouldSyncCreditCards(creditCardEngineIncluded, key: creditCardKey) { syncCreditCards in
                self.doRegisterSyncEngines(engines,
                                           syncLogins,
                                           loginKey,
                                           syncCreditCards,
                                           creditCardKey) { registeredEngineData in completion(registeredEngineData) }
            }
        }
    }

    private func doRegisterSyncEngines(_ engines: [RustSyncManagerAPI.TogglableEngine],
                                       _ syncLogins: Bool,
                                       _ loginKey: String?,
                                       _ syncCreditCards: Bool,
                                       _ creditCardKey: String?,
                                       completion: @escaping @Sendable (([String], [String: String])) -> Void) {
        var localEncryptionKeys: [String: String] = [:]
        var rustEngines: [String] = []
        var registeredAutofill = false
        var registeredPlaces = false

        for engine in engines.filter({ self.syncManagerAPI.rustTogglableEngines.contains($0) }) {
            switch engine {
            case .tabs:
                self.tabs.registerWithSyncManager()
                rustEngines.append(engine.rawValue)
            case .passwords:
                if syncLogins, loginKey != nil {
                    self.logins.registerWithSyncManager()
                    rustEngines.append(engine.rawValue)
                }
            case .creditcards:
                if syncCreditCards, let key = creditCardKey {
                    // checking if autofill was already registered with addresses
                    if !registeredAutofill {
                        self.autofill.registerWithSyncManager()
                        registeredAutofill = true
                    }
                    localEncryptionKeys[engine.rawValue] = key
                    rustEngines.append(engine.rawValue)
                }
            case .addresses:
                // checking if autofill was already registered with credit cards
                if !registeredAutofill {
                    self.autofill.registerWithSyncManager()
                    registeredAutofill = true
                }
                rustEngines.append(engine.rawValue)
            case .bookmarks, .history:
                if !registeredPlaces {
                    self.places.registerWithSyncManager()
                    registeredPlaces = true
                }
                rustEngines.append(engine.rawValue)
            }
        }
        completion((rustEngines, localEncryptionKeys))
    }

    func getEnginesAndKeys(engines: [RustSyncManagerAPI.TogglableEngine],
                           completion: @escaping @Sendable (([String], [String: String])) -> Void) {
        logins.getStoredKey { loginResult in
            let loginKey: String?

            switch loginResult {
            case .success(let key):
                loginKey = key
            case .failure(let err):
                self.logger.log(
                    "Login encryption key could not be retrieved for syncing: \(err)",
                    level: .warning,
                    category: .sync
                )
                loginKey = nil
                self.logins.reportPreSyncKeyRetrievalFailure(err: err.localizedDescription)
            }

            self.autofill.getStoredKey { creditCardResult in
                var creditCardKey: String?
                switch creditCardResult {
                case .success(let key):
                    creditCardKey = key
                case .failure(let err):
                    self.logger.log(
                        "Credit card encryption key could not be retrieved for syncing: \(err)",
                        level: .warning,
                        category: .sync
                    )
                    creditCardKey = nil
                    self.autofill.reportPreSyncKeyRetrievalFailure(err: err.localizedDescription)
                }

                // calling `getEnginesWithRetrievedKeys` to remove engines that will fail to sync because
                // the encryption key is missing
                let enginesToSync = self.getEnginesWithRetrievedKeys(creditCardKey, loginKey, engines)
                self.registerSyncEngines(engines: enginesToSync,
                                         loginKey: loginKey,
                                         creditCardKey: creditCardKey,
                                         completion: completion)
            }
        }
    }

   func getEnginesWithRetrievedKeys(_ creditCardKey: String?,
                                    _ loginKey: String?,
                                    _ engines: [RustSyncManagerAPI.TogglableEngine]
                                   ) -> [RustSyncManagerAPI.TogglableEngine] {
       var enginesToSync = engines

       if loginKey == nil {
           enginesToSync = enginesToSync.filter { $0 != RustSyncManagerAPI.TogglableEngine.passwords }
       }

       if creditCardKey == nil {
           enginesToSync = enginesToSync.filter { $0 != RustSyncManagerAPI.TogglableEngine.creditcards }
       }

       return enginesToSync
    }

    private func doSync(params: SyncParams,
                        perDeviceSyncEnabled: Bool = false,
                        completion: @escaping @Sendable (SyncResult) -> Void) {
        beginSyncing()
        syncManagerAPI.sync(params: params) { syncResult in
            // Save the persisted state
            if !syncResult.persistedState.isEmpty {
                self.prefs
                    .setString(syncResult.persistedState,
                               forKey: PrefsKeys.RustSyncManagerPersistedState)
            }

            let declinedEngines = String(describing: syncResult.declined ?? [])
            let telemetryData = syncResult.telemetryJson ??
                "(No telemetry data was returned)"
            let telemetryMessage = "\(String(describing: telemetryData))"

            self.logger.log("Finished syncing with status: \(syncResult.status), declined engines: \(declinedEngines)",
                            level: .info,
                            category: .sync,
                            extra: ["telemetry": telemetryMessage])

            if perDeviceSyncEnabled {
                if syncResult.status == .ok, let accountEngineChoices = syncResult.accountEngineChoices {
                    self.updateEnginePrefs(declined: accountEngineChoices.declined,
                                           perDeviceSyncEnabled: true)
                }
            } else if let declined = syncResult.declined {
                self.updateEnginePrefs(declined: declined)
            }

            self.endSyncing(syncResult)
            completion(syncResult)
        }
    }

    func updateEnginePrefs(declined: [String],
                           perDeviceSyncEnabled: Bool = false) {
        if perDeviceSyncEnabled {
            if !hasEngineEnablementsSet() {
                // Only set the missing engine enablements so the device's existing choices are kept
                syncManagerAPI.rustTogglableEngines.forEach({
                    let engine = $0.rawValue
                    let enabledPref = "engine.\(engine).enabled"
                    let stateChangedPref = "engine.\(engine).enabledStateChanged"

                    if self.prefsForSync.boolForKey(enabledPref) == nil {
                        self.prefsForSync.setBool(!declined.contains(engine), forKey: enabledPref)
                    }

                    // These state change prefs aren't needed for per-device sync so we clear them.
                    // When the legacy sync code is removed these can probably go with them.
                    self.prefsForSync.setObject(nil, forKey: stateChangedPref)
                })

                // Clear the sign-up declined engines so checkCreditCardEngineEnablement reads the prefs set above
                UserDefaults.standard.removeObject(forKey: fxaDeclinedEngines)
            }
        } else {
            // Save declined/enabled engines - we assume the engines
            // not included in the returned `declined` property of the
            // result of the sync manager `sync` are enabled.

            let updateEnginePref: (String, Bool) -> Void = { engine, enabled in
                let enabledPref = "engine.\(engine).enabled"
                self.prefsForSync.setBool(enabled, forKey: enabledPref)

                let stateChangedPref = "engine.\(engine).enabledStateChanged"
                self.prefsForSync.setObject(nil, forKey: stateChangedPref)

                let enablementDetails = [enabledPref: String(enabled)]
                self.logger.log("Finished setting \(engine) enablement prefs",
                                level: .info,
                                category: .sync,
                                extra: enablementDetails)
            }

            syncManagerAPI.rustTogglableEngines.forEach({
                if declined.contains($0.rawValue) {
                    updateEnginePref($0.rawValue, false)
                } else {
                    updateEnginePref($0.rawValue, true)
                }
            })
        }
    }

    func filterEnginesByEnabledEngines(enginesToSync: [String],
                                       enabledEngines: [String]?) -> [String] {
        // Until the device has engine choices, only the clients engine syncs, so they can be seeded from the account
        guard let enabledEngines else { return [] }
        return enginesToSync.filter { enabledEngines.contains($0) }
    }

    private func syncRustEngines(why: SyncReason,
                                 engines: [String]) -> Deferred<Maybe<SyncResult>> {
        let perDeviceSyncEnabled = self.prefs.boolForKey(PrefsKeys.PerDeviceSyncEnabled) ?? false
        let deferred = Deferred<Maybe<SyncResult>>()
        let enabledEngines = getEnabledEnginesForDevice()
        let enginesToSync = perDeviceSyncEnabled ?
            filterEnginesByEnabledEngines(enginesToSync: engines, enabledEngines: enabledEngines) :
            engines

        logger.log("Syncing \(enginesToSync)", level: .info, category: .sync)
        guard let accountManager = RustFirefoxAccounts.shared.accountManager else {
            return deferred
        }

        // Prefer accountState over deviceConstellation for the current
        // device ID to avoid a possible server round-trip. This runs off the
        // main thread so the blocking FFI call can't hang the UI.
        // swiftlint:disable closure_body_length
        accountManager.getCurrentDeviceId { deviceIDResult in
            guard case .success(let deviceId) = deviceIDResult else {
                self.logger.log("Device Id could not be retrieved",
                                level: .warning,
                                category: .sync)
                deferred.fill(Maybe(failure: DeviceIdError()))
                return
            }

            accountManager.getAccessToken(scope: OAuthScope.oldSync) { result in
                guard let accessTokenInfo = try? result.get(),
                      let key = accessTokenInfo.key else {
                    deferred.fill(Maybe(failure: ScopedKeyError()))
                    return
                }

                accountManager.getTokenServerEndpointURL { result in
                    guard case .success(let tokenServerEndpointURL) = result else {
                        deferred.fill(Maybe(failure: NoTokenServerURLError()))
                        return
                    }

                    self.getEnginesAndKeys(engines: enginesToSync.compactMap {
                        RustSyncManagerAPI.TogglableEngine(rawValue: $0)
                    }) { (rustEngines, localEncryptionKeys) in
                        let params = SyncParams(
                            reason: why,
                            engines: SyncEngineSelection.some(engines: rustEngines),
                            engineChoicesModel: perDeviceSyncEnabled ?
                                .device :
                                .account(enabledChanges: self.getEngineEnablementChangesForAccount()),
                            enabledEngines: enabledEngines,
                            localEncryptionKeys: localEncryptionKeys,
                            authInfo: self.createSyncAuthInfo(key: key,
                                                              accessTokenInfo: accessTokenInfo,
                                                              tokenServerEndpointURL: tokenServerEndpointURL),
                            persistedState:
                                self.prefs
                                    .stringForKey(PrefsKeys.RustSyncManagerPersistedState),
                            deviceSettings: self.createDeviceSettings(
                                deviceId: deviceId,
                                accountManager: accountManager))

                        self.doSync(params: params,
                                    perDeviceSyncEnabled: perDeviceSyncEnabled) { syncResult in
                            deferred.fill(Maybe(success: syncResult))
                        }
                    }
                }
            }
        }
        // swiftlint:enable closure_body_length
        return deferred
    }

    private func createSyncAuthInfo(key: ScopedKey,
                                    accessTokenInfo: AccessTokenInfo,
                                    tokenServerEndpointURL: URL) -> SyncAuthInfo {
        return SyncAuthInfo(
            kid: key.kid,
            fxaAccessToken: accessTokenInfo.token,
            syncKey: key.k,
            tokenserverUrl: tokenServerEndpointURL.absoluteString)
    }

    private func createDeviceSettings(deviceId: String, accountManager: FxAccountManager) -> DeviceSettings {
        return DeviceSettings(
            fxaDeviceId: deviceId,
            name: accountManager.deviceConfig.name,
            kind: accountManager.deviceConfig.deviceType)
    }

    @discardableResult
    public func syncEverything(why: SyncReason) -> Success {
        // Convert Deferred<Maybe<SyncResult>> into Deferred<Maybe<Void>>:
        // - If sync succeeds, return success with ().
        // - If sync fails, propagate the same failure.
        return syncRustEngines(
            why: why,
            engines: syncManagerAPI.rustTogglableEngines.compactMap { $0.rawValue }
        ).map { $0.map { _ in () } }
    }

    /**
     * Allows selective sync of different collections, for use by external APIs.
     * Some help is given to callers who use different namespaces (specifically: `passwords` is mapped to `logins`)
     * and to preserve some ordering rules.
     */
    public func syncNamedCollections(why: SyncReason, names: [String]) -> Deferred<Maybe<SyncResult>> {
        // Massage the list of names into engine identifiers.var engines = [String]()
        var engines = [String]()

        // There may be duplicates in `names` so we are removing them here
        for name in names where !engines.contains(name) {
            engines.append(name)
        }

        return syncRustEngines(why: why, engines: engines)
    }

    public func reportEngineToggledTelemetry(engine: String,
                                             enabled: Bool,
                                             enabledCount: Int32?) {
        self.syncManagerAPI.reportEngineToggledSyncSettingsTelemetry(engine: engine,
                                                                     enabled: enabled,
                                                                     enabledCount: enabledCount)
    }

    /**
     * A specialized version of `syncNamedCollections` for execution after a sync settings change. Allows selective
     * sync of different collections and retries the sync if the initial call is backed off.
     */
    public func syncPostSyncSettingsChange(why: SyncReason,
                                           names: [String],
                                           perDeviceSyncEnabled: Bool) {
        // report sync settings telemetry changes
        if perDeviceSyncEnabled {
            // Skip reporting until the device's engine choices are seeded, otherwise every engine reads as disabled
            if let enabledEngines = getEnabledEnginesForDevice() {
                let disabledEngines = syncManagerAPI.rustTogglableEngines
                    .map(\.rawValue)
                    .filter { !enabledEngines.contains($0) }
                self.syncManagerAPI.reportSaveSyncSettingsTelemetry(enabledEngines: enabledEngines,
                                                                    disabledEngines: disabledEngines)
            }
        } else {
            let enablements = getEngineEnablementChangesForAccount(withStateChange: false)
            self.syncManagerAPI.reportSaveSyncSettingsTelemetry(
                enabledEngines: Array(enablements.filter({ $0.value }).keys),
                disabledEngines: Array(enablements.filter({ !$0.value }).keys)
            )
        }

        syncNamedCollections(why: why, names: names).upon { result in
            guard result.isSuccess, let syncResult = result.successValue else {
                return
            }

            // If the sync was backed off, retry it after a delay.
            if syncResult.status == .backedOff {
                self.retrySyncAfterDelay(why: why, names: names)
            }
        }
    }

    public func reportOpenSyncSettingsMenuTelemetry() {
        self.syncManagerAPI.reportOpenSyncSettingsMenuTelemetry()
    }

    private func retrySyncAfterDelay(why: SyncReason, names: [String]) {
        self.syncBackOffTimer?.invalidate()

        self.syncBackOffTimer = Timer.scheduledTimer(withTimeInterval: self.syncBackOffDelay,
                                                     repeats: false) { _ in
            _ = self.syncNamedCollections(why: why, names: names)
        }
    }

    public func syncTabs() -> Deferred<Maybe<SyncResult>> {
        return syncRustEngines(why: .user, engines: ["tabs"])
    }

    public func syncHistory() -> Deferred<Maybe<SyncResult>> {
        return syncRustEngines(why: .user, engines: ["history"])
    }
}
