// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

@testable import Client
import Shared
import Sync
import TestKit
import XCTest

class RustSyncManagerTests: XCTestCase {
    enum Keys {
        static let bookmarksStateChangedPrefKey = "sync.engine.bookmarks.enabledStateChanged"
        static let bookmarksEnabledPrefKey = "sync.engine.bookmarks.enabled"
        static let creditcardsStateChangedPrefKey = "sync.engine.creditcards.enabledStateChanged"
        static let creditcardsEnabledPrefKey = "sync.engine.creditcards.enabled"
        static let addressesStateChangedPrefKey = "sync.engine.addresses.enabledStateChanged"
        static let addressesEnabledPrefKey = "sync.engine.addresses.enabled"
        static let historyStateChangedPrefKey = "sync.engine.history.enabledStateChanged"
        static let historyEnabledPrefKey = "sync.engine.history.enabled"
        static let passwordsStateChangedPrefKey = "sync.engine.passwords.enabledStateChanged"
        static let passwordsEnabledPrefKey = "sync.engine.passwords.enabled"
        static let tabsStateChangedPrefKey = "sync.engine.tabs.enabledStateChanged"
        static let tabsEnabledPrefKey = "sync.engine.tabs.enabled"

        static let allEnabledPrefKeys = [
            tabsEnabledPrefKey,
            passwordsEnabledPrefKey,
            bookmarksEnabledPrefKey,
            historyEnabledPrefKey,
            creditcardsEnabledPrefKey,
            addressesEnabledPrefKey
        ]
    }

    private var rustSyncManager: RustSyncManager!
    private var profile: MockBrowserProfile!

    private var logins: MockLoginProvider!
    private var autofill: MockAutofill!
    private var places: MockPlaces!
    private var tabs: MockRemoteTabs!

    override func setUp() {
        super.setUp()
        logins = MockLoginProvider()
        autofill = MockAutofill()
        places = MockPlaces()
        tabs = MockRemoteTabs()

        profile = MockBrowserProfile(localName: "RustSyncManagerTests")
        rustSyncManager = RustSyncManager(profile: profile,
                                          creditCardAutofillEnabled: true,
                                          logger: MockLogger(),
                                          logins: logins,
                                          autofill: autofill,
                                          places: places,
                                          tabs: tabs,
                                          notificationCenter: MockNotificationCenter())
        rustSyncManager.syncManagerAPI = RustSyncManagerAPI(dispatchQueue: MockDispatchQueue())
        profile.syncManager = rustSyncManager
    }

    override func tearDown() {
        rustSyncManager = nil
        UserDefaults.standard.removeObject(forKey: "fxa.cwts.declinedSyncEngines")
        profile.prefs.clearAll()
        profile.removeDirectory()
        profile = nil
        super.tearDown()
    }

    func testGetEnginesAndKeys_withLoginsVerified() {
        logins.loginsVerified = true
        let engines: [RustSyncManagerAPI.TogglableEngine] = [
            .bookmarks,
            .creditcards,
            .history,
            .passwords,
            .tabs,
            .addresses
        ]

        rustSyncManager.getEnginesAndKeys(engines: engines) { [tabs, logins, autofill, places] (engines, keys) in
            XCTAssertEqual(engines.count, 6)

            XCTAssertEqual(engines[safe: 0], "bookmarks")
            XCTAssertEqual(engines[safe: 1], "creditcards")
            XCTAssertEqual(engines[safe: 2], "history")
            XCTAssertEqual(engines[safe: 3], "passwords")
            XCTAssertEqual(engines[safe: 4], "tabs")
            XCTAssertEqual(engines[safe: 5], "addresses")
            XCTAssertFalse(keys.isEmpty)

            XCTAssertNotNil(keys["creditcards"])

            XCTAssertEqual(tabs?.registerWithSyncManagerCalled, 1)
            XCTAssertEqual(logins?.registerWithSyncManagerCalled, 1)
            XCTAssertEqual(autofill?.registerWithSyncManagerCalled, 1)
            XCTAssertEqual(places?.registerWithSyncManagerCalled, 1)
        }
    }

    func testGetEnginesWithRetrievedKeys() {
        let enginesToSync = rustSyncManager
            .getEnginesWithRetrievedKeys("testCCKey",
                                         "testLoginsKey",
                                         rustSyncManager.syncManagerAPI.rustTogglableEngines)
        XCTAssertEqual(enginesToSync.count, 6)
        XCTAssertTrue(enginesToSync.contains(.creditcards))
        XCTAssertTrue(enginesToSync.contains(.passwords))

        let enginesToSync2 = rustSyncManager
            .getEnginesWithRetrievedKeys(nil, nil, rustSyncManager.syncManagerAPI.rustTogglableEngines)
        XCTAssertEqual(enginesToSync2.count, 4)
        XCTAssertFalse(enginesToSync2.contains(.creditcards))
        XCTAssertFalse(enginesToSync2.contains(.passwords))

        let enginesToSync3 = rustSyncManager
            .getEnginesWithRetrievedKeys("testCCKey",
                                         nil,
                                         rustSyncManager.syncManagerAPI.rustTogglableEngines)
        XCTAssertEqual(enginesToSync3.count, 5)
        XCTAssertTrue(enginesToSync3.contains(.creditcards))
        XCTAssertFalse(enginesToSync3.contains(.passwords))

        let enginesToSync4 = rustSyncManager
            .getEnginesWithRetrievedKeys(nil,
                                         "testLoginsKey",
                                         rustSyncManager.syncManagerAPI.rustTogglableEngines)
        XCTAssertEqual(enginesToSync4.count, 5)
        XCTAssertFalse(enginesToSync4.contains(.creditcards))
        XCTAssertTrue(enginesToSync4.contains(.passwords))
    }

    func testGetEnginesAndKeys_withOutLoginsVerified() {
        logins.loginsVerified = false
        let engines: [RustSyncManagerAPI.TogglableEngine] = [
            .bookmarks,
            .creditcards,
            .history,
            .passwords,
            .tabs,
            .addresses
        ]

        rustSyncManager.getEnginesAndKeys(engines: engines) { [tabs, logins, autofill, places] (engines, keys) in
            XCTAssertEqual(engines.count, 5)

            XCTAssertEqual(engines[safe: 0], "bookmarks")
            XCTAssertEqual(engines[safe: 1], "creditcards")
            XCTAssertEqual(engines[safe: 2], "history")
            XCTAssertEqual(engines[safe: 3], "tabs")
            XCTAssertEqual(engines[safe: 4], "addresses")
            XCTAssertFalse(keys.isEmpty)

            XCTAssertNotNil(keys["creditcards"])

            XCTAssertEqual(tabs?.registerWithSyncManagerCalled, 1)
            XCTAssertEqual(logins?.registerWithSyncManagerCalled, 0)
            XCTAssertEqual(autofill?.registerWithSyncManagerCalled, 1)
            XCTAssertEqual(places?.registerWithSyncManagerCalled, 1)
        }
    }

    // Temp. Disabled: https://mozilla-hub.atlassian.net/browse/FXIOS-7505
    func testGetEnginesAndKeysWithNoKey() {
        rustSyncManager.getEnginesAndKeys(engines: [.tabs]) { (engines, keys) in
            XCTAssertEqual(engines.count, 1)
            XCTAssertTrue(engines.contains("tabs"))
            XCTAssertTrue(keys.isEmpty)
        }
    }

    func testGetEngineEnablementChangesForAccountWithNewAccount() {
        let declinedEngines = ["tabs", "creditcards"]
        UserDefaults.standard.set(declinedEngines, forKey: "fxa.cwts.declinedSyncEngines")
        let changes = rustSyncManager.getEngineEnablementChangesForAccount()
        XCTAssertFalse(changes["tabs"]!)
        XCTAssertFalse(changes["creditcards"]!)
    }

    func testGetEngineEnablementChangesForAccountWithNoChanges() {
        let changes = rustSyncManager.getEngineEnablementChangesForAccount()
        XCTAssertTrue(changes.isEmpty)
    }

    func testGetEngineEnablementChangesForAccountWithNoRecentChanges() {
        profile.prefs.setBool(true, forKey: Keys.bookmarksEnabledPrefKey)

        let changes = rustSyncManager.getEngineEnablementChangesForAccount()
        XCTAssertTrue(changes.isEmpty)
    }

    func testGetEngineEnablementChangesForAccountWithRecentChanges() {
        profile.prefs.setBool(true, forKey: Keys.bookmarksStateChangedPrefKey)
        profile.prefs.setBool(true, forKey: Keys.bookmarksEnabledPrefKey)
        profile.prefs.setBool(true, forKey: Keys.creditcardsStateChangedPrefKey)
        profile.prefs.setBool(false, forKey: Keys.creditcardsEnabledPrefKey)

        let changes = rustSyncManager.getEngineEnablementChangesForAccount()
        XCTAssertTrue(changes["bookmarks"]!)
        XCTAssertFalse(changes["creditcards"]!)
    }

    // Temp. Disabled: https://mozilla-hub.atlassian.net/browse/FXIOS-7505
    func testUpdateEnginePrefs_bookmarksEnabled() throws {
        profile.prefs.setBool(true, forKey: Keys.bookmarksEnabledPrefKey)
        profile.prefs.setBool(true, forKey: Keys.bookmarksStateChangedPrefKey)

        let declined = ["bookmarks", "creditcards", "passwords"]
        rustSyncManager.updateEnginePrefs(declined: declined)

        let key = try XCTUnwrap(profile.prefs.boolForKey(Keys.bookmarksEnabledPrefKey))
        XCTAssertFalse(key)
        XCTAssertNil(profile.prefs.boolForKey(Keys.bookmarksStateChangedPrefKey))
    }

    func testUpdateEnginePrefs_creditCardEnabled() throws {
        profile.prefs.setBool(true, forKey: Keys.creditcardsEnabledPrefKey)
        profile.prefs.setBool(true, forKey: Keys.creditcardsStateChangedPrefKey)

        let declined = ["bookmarks", "creditcards", "passwords"]
        rustSyncManager.updateEnginePrefs(declined: declined)

        let key = try XCTUnwrap(profile.prefs.boolForKey(Keys.creditcardsEnabledPrefKey))
        XCTAssertFalse(key)
        XCTAssertNil(profile.prefs.boolForKey(Keys.creditcardsStateChangedPrefKey))
    }

    func testUpdateEnginePrefs_historyEnabled() throws {
        profile.prefs.setBool(true, forKey: Keys.historyEnabledPrefKey)
        profile.prefs.setBool(false, forKey: Keys.historyStateChangedPrefKey)

        let declined = ["bookmarks", "creditcards", "passwords"]
        rustSyncManager.updateEnginePrefs(declined: declined)

        let key = try XCTUnwrap(profile.prefs.boolForKey(Keys.historyEnabledPrefKey))
        XCTAssertTrue(key)
        XCTAssertNil(profile.prefs.boolForKey(Keys.historyStateChangedPrefKey))
    }

    func testUpdateEnginePrefs_passwordsEnabled() throws {
        profile.prefs.setBool(false, forKey: Keys.passwordsEnabledPrefKey)
        profile.prefs.setBool(false, forKey: Keys.passwordsStateChangedPrefKey)

        let declined = ["bookmarks", "creditcards", "passwords"]
        rustSyncManager.updateEnginePrefs(declined: declined)

        let key = try XCTUnwrap(profile.prefs.boolForKey(Keys.passwordsEnabledPrefKey))
        XCTAssertFalse(key)
        XCTAssertNil(profile.prefs.boolForKey(Keys.passwordsStateChangedPrefKey))
    }

    func testUpdateEnginePrefs_tabsEnabled() throws {
        profile.prefs.setBool(false, forKey: Keys.tabsEnabledPrefKey)
        profile.prefs.setBool(true, forKey: Keys.tabsStateChangedPrefKey)

        let declined = ["bookmarks", "creditcards", "passwords"]
        rustSyncManager.updateEnginePrefs(declined: declined)

        let key = try XCTUnwrap(profile.prefs.boolForKey(Keys.tabsEnabledPrefKey))
        XCTAssertTrue(key)
        XCTAssertNil(profile.prefs.boolForKey(Keys.tabsStateChangedPrefKey))
    }

    // FXIOS-8331: Disable History Highlight tests while FXIOS-8059 (Epic) is in progress
    // FXIOS-8367: Added a ticket to enable these tests when we re-enable history highlights
    func testUpdateEnginePrefs_addressesEnabled() throws {
        profile.prefs.setBool(true, forKey: Keys.addressesEnabledPrefKey)
        profile.prefs.setBool(true, forKey: Keys.addressesStateChangedPrefKey)

        let declined = ["bookmarks", "creditcards", "passwords"]
        rustSyncManager.updateEnginePrefs(declined: declined)

        let key = try XCTUnwrap(profile.prefs.boolForKey(Keys.addressesEnabledPrefKey))
        XCTAssertTrue(key)
        XCTAssertNil(profile.prefs.boolForKey(Keys.addressesStateChangedPrefKey))
    }

    // FXIOS-8331: Disable History Highlight tests while FXIOS-8059 (Epic) is in progress
    // FXIOS-8367: Added a ticket to enable these tests when we re-enable history highlights
    func testUpdateEnginePrefs_addressesDisabled() throws {
        profile.prefs.setBool(false, forKey: Keys.addressesEnabledPrefKey)
        profile.prefs.setBool(false, forKey: Keys.addressesStateChangedPrefKey)

        let declined = ["bookmarks", "addresses", "passwords"]
        rustSyncManager.updateEnginePrefs(declined: declined)

        let key = try XCTUnwrap(profile.prefs.boolForKey(Keys.addressesEnabledPrefKey))
        XCTAssertFalse(key)
        XCTAssertNil(profile.prefs.boolForKey(Keys.addressesStateChangedPrefKey))
    }

    // MARK: - hasEngineEnablementsSet

    func testHasEngineEnablementsSet_noPrefsSet_returnsFalse() {
        XCTAssertFalse(rustSyncManager.hasEngineEnablementsSet())
    }

    func testHasEngineEnablementsSet_somePrefsSet_returnsFalse() {
        profile.prefs.setBool(true, forKey: Keys.tabsEnabledPrefKey)
        profile.prefs.setBool(false, forKey: Keys.historyEnabledPrefKey)

        XCTAssertFalse(rustSyncManager.hasEngineEnablementsSet())
    }

    func testHasEngineEnablementsSet_allButOnePrefSet_returnsFalse() {
        Keys.allEnabledPrefKeys
            .filter { $0 != Keys.addressesEnabledPrefKey }
            .forEach { profile.prefs.setBool(true, forKey: $0) }

        XCTAssertFalse(rustSyncManager.hasEngineEnablementsSet())
    }

    func testHasEngineEnablementsSet_allPrefsEnabled_returnsTrue() {
        Keys.allEnabledPrefKeys.forEach { profile.prefs.setBool(true, forKey: $0) }

        XCTAssertTrue(rustSyncManager.hasEngineEnablementsSet())
    }

    func testHasEngineEnablementsSet_allPrefsDisabled_returnsTrue() {
        Keys.allEnabledPrefKeys.forEach { profile.prefs.setBool(false, forKey: $0) }

        XCTAssertTrue(rustSyncManager.hasEngineEnablementsSet())
    }

    func testHasEngineEnablementsSet_onlyStateChangedPrefsSet_returnsFalse() {
        profile.prefs.setBool(true, forKey: Keys.tabsStateChangedPrefKey)
        profile.prefs.setBool(true, forKey: Keys.historyStateChangedPrefKey)

        XCTAssertFalse(rustSyncManager.hasEngineEnablementsSet())
    }

    func testHasEngineEnablementsSet_afterAccountModelUpdate_returnsTrue() {
        rustSyncManager.updateEnginePrefs(declined: ["bookmarks"])

        XCTAssertTrue(rustSyncManager.hasEngineEnablementsSet())
    }

    func testHasEngineEnablementsSet_afterPerDeviceSeeding_returnsTrue() {
        rustSyncManager.updateEnginePrefs(declined: ["passwords"], perDeviceSyncEnabled: true)

        XCTAssertTrue(rustSyncManager.hasEngineEnablementsSet())
    }

    // MARK: - filterEnginesByEnabledEngines

    func testFilterEnginesByEnabledEngines_noDeviceChoices_returnsEmpty() {
        let result = rustSyncManager.filterEnginesByEnabledEngines(
            enginesToSync: ["tabs", "history", "bookmarks"],
            enabledEngines: nil
        )

        XCTAssertEqual(result, [])
    }

    func testFilterEnginesByEnabledEngines_allEnginesEnabled_returnsAllEngines() {
        let result = rustSyncManager.filterEnginesByEnabledEngines(
            enginesToSync: ["tabs", "history", "bookmarks"],
            enabledEngines: ["tabs", "history", "bookmarks"]
        )

        XCTAssertEqual(result, ["tabs", "history", "bookmarks"])
    }

    func testFilterEnginesByEnabledEngines_someEnginesDisabled_returnsOnlyEnabledEngines() {
        let result = rustSyncManager.filterEnginesByEnabledEngines(
            enginesToSync: ["tabs", "history", "bookmarks", "passwords"],
            enabledEngines: ["tabs", "passwords"]
        )

        XCTAssertEqual(result, ["tabs", "passwords"])
    }

    func testFilterEnginesByEnabledEngines_allEnginesDisabled_returnsEmpty() {
        let result = rustSyncManager.filterEnginesByEnabledEngines(
            enginesToSync: ["tabs", "history"],
            enabledEngines: []
        )

        XCTAssertEqual(result, [])
    }

    func testFilterEnginesByEnabledEngines_moreEnginesEnabledThanRequested_returnsOnlyRequested() {
        let result = rustSyncManager.filterEnginesByEnabledEngines(
            enginesToSync: ["tabs"],
            enabledEngines: ["tabs", "history", "bookmarks"]
        )

        XCTAssertEqual(result, ["tabs"])
    }

    func testFilterEnginesByEnabledEngines_keepsRequestedOrder() {
        let result = rustSyncManager.filterEnginesByEnabledEngines(
            enginesToSync: ["history", "tabs", "bookmarks"],
            enabledEngines: ["bookmarks", "tabs", "history"]
        )

        XCTAssertEqual(result, ["history", "tabs", "bookmarks"])
    }

    func testFilterEnginesByEnabledEngines_noEnginesRequested_returnsEmpty() {
        let result = rustSyncManager.filterEnginesByEnabledEngines(
            enginesToSync: [],
            enabledEngines: ["tabs", "history"]
        )

        XCTAssertEqual(result, [])
    }

    // MARK: - getEnabledEnginesForDevice

    func testGetEnabledEnginesForDevice_noPrefsSet_returnsNil() {
        XCTAssertNil(rustSyncManager.getEnabledEnginesForDevice())
    }

    func testGetEnabledEnginesForDevice_somePrefsSet_returnsNil() {
        profile.prefs.setBool(true, forKey: Keys.tabsEnabledPrefKey)
        profile.prefs.setBool(true, forKey: Keys.historyEnabledPrefKey)

        XCTAssertNil(rustSyncManager.getEnabledEnginesForDevice())
    }

    func testGetEnabledEnginesForDevice_allPrefsEnabled_returnsAllEngines() {
        Keys.allEnabledPrefKeys.forEach { profile.prefs.setBool(true, forKey: $0) }

        XCTAssertEqual(rustSyncManager.getEnabledEnginesForDevice(),
                       ["tabs", "passwords", "bookmarks", "history", "creditcards", "addresses"])
    }

    func testGetEnabledEnginesForDevice_allPrefsDisabled_returnsEmpty() {
        Keys.allEnabledPrefKeys.forEach { profile.prefs.setBool(false, forKey: $0) }

        XCTAssertEqual(rustSyncManager.getEnabledEnginesForDevice(), [])
    }

    func testGetEnabledEnginesForDevice_somePrefsDisabled_returnsOnlyEnabledEngines() {
        Keys.allEnabledPrefKeys.forEach { profile.prefs.setBool(true, forKey: $0) }
        profile.prefs.setBool(false, forKey: Keys.passwordsEnabledPrefKey)
        profile.prefs.setBool(false, forKey: Keys.historyEnabledPrefKey)

        XCTAssertEqual(rustSyncManager.getEnabledEnginesForDevice(),
                       ["tabs", "bookmarks", "creditcards", "addresses"])
    }

    func testGetEnabledEnginesForDevice_afterPerDeviceSeeding_excludesDeclinedEngines() {
        rustSyncManager.updateEnginePrefs(declined: ["passwords", "creditcards"], perDeviceSyncEnabled: true)

        XCTAssertEqual(rustSyncManager.getEnabledEnginesForDevice(),
                       ["tabs", "bookmarks", "history", "addresses"])
    }

    func testGetEnabledEnginesForDevice_ignoresStateChangedPrefs() {
        Keys.allEnabledPrefKeys.forEach { profile.prefs.setBool(true, forKey: $0) }
        profile.prefs.setBool(false, forKey: Keys.tabsStateChangedPrefKey)

        XCTAssertEqual(rustSyncManager.getEnabledEnginesForDevice(),
                       ["tabs", "passwords", "bookmarks", "history", "creditcards", "addresses"])
    }

    // MARK: - updateEnginePrefs (per-device)

    func testUpdateEnginePrefs_perDevice_noPrefsSet_seedsFromDeclined() {
        rustSyncManager.updateEnginePrefs(declined: ["passwords", "creditcards"], perDeviceSyncEnabled: true)

        XCTAssertEqual(profile.prefs.boolForKey(Keys.passwordsEnabledPrefKey), false)
        XCTAssertEqual(profile.prefs.boolForKey(Keys.creditcardsEnabledPrefKey), false)
        XCTAssertEqual(profile.prefs.boolForKey(Keys.tabsEnabledPrefKey), true)
        XCTAssertEqual(profile.prefs.boolForKey(Keys.bookmarksEnabledPrefKey), true)
        XCTAssertEqual(profile.prefs.boolForKey(Keys.historyEnabledPrefKey), true)
        XCTAssertEqual(profile.prefs.boolForKey(Keys.addressesEnabledPrefKey), true)
    }

    func testUpdateEnginePrefs_perDevice_noneDeclined_enablesAllEngines() {
        rustSyncManager.updateEnginePrefs(declined: [], perDeviceSyncEnabled: true)

        Keys.allEnabledPrefKeys.forEach {
            XCTAssertEqual(profile.prefs.boolForKey($0), true, $0)
        }
    }

    func testUpdateEnginePrefs_perDevice_somePrefsSet_keepsExistingChoices() {
        profile.prefs.setBool(false, forKey: Keys.tabsEnabledPrefKey)
        profile.prefs.setBool(true, forKey: Keys.passwordsEnabledPrefKey)

        rustSyncManager.updateEnginePrefs(declined: ["passwords", "history"], perDeviceSyncEnabled: true)

        // Existing choices win over the account's declined list
        XCTAssertEqual(profile.prefs.boolForKey(Keys.tabsEnabledPrefKey), false)
        XCTAssertEqual(profile.prefs.boolForKey(Keys.passwordsEnabledPrefKey), true)
        // Missing prefs are seeded from the declined list
        XCTAssertEqual(profile.prefs.boolForKey(Keys.historyEnabledPrefKey), false)
        XCTAssertEqual(profile.prefs.boolForKey(Keys.bookmarksEnabledPrefKey), true)
        XCTAssertEqual(profile.prefs.boolForKey(Keys.creditcardsEnabledPrefKey), true)
        XCTAssertEqual(profile.prefs.boolForKey(Keys.addressesEnabledPrefKey), true)
    }

    func testUpdateEnginePrefs_perDevice_newEngineMissing_onlySeedsNewEngine() {
        let existingKeys = Keys.allEnabledPrefKeys.filter { $0 != Keys.addressesEnabledPrefKey }
        existingKeys.forEach { profile.prefs.setBool(false, forKey: $0) }

        rustSyncManager.updateEnginePrefs(declined: [], perDeviceSyncEnabled: true)

        XCTAssertEqual(profile.prefs.boolForKey(Keys.addressesEnabledPrefKey), true)
        existingKeys.forEach {
            XCTAssertEqual(profile.prefs.boolForKey($0), false, $0)
        }
    }

    func testUpdateEnginePrefs_perDevice_allPrefsSet_doesNothing() {
        Keys.allEnabledPrefKeys.forEach { profile.prefs.setBool(true, forKey: $0) }
        profile.prefs.setBool(true, forKey: Keys.tabsStateChangedPrefKey)

        rustSyncManager.updateEnginePrefs(declined: ["tabs", "passwords"], perDeviceSyncEnabled: true)

        Keys.allEnabledPrefKeys.forEach {
            XCTAssertEqual(profile.prefs.boolForKey($0), true, $0)
        }
        XCTAssertNotNil(profile.prefs.boolForKey(Keys.tabsStateChangedPrefKey))
    }

    func testUpdateEnginePrefs_perDevice_seeding_clearsStateChangedPrefs() {
        profile.prefs.setBool(true, forKey: Keys.tabsStateChangedPrefKey)
        profile.prefs.setBool(false, forKey: Keys.historyStateChangedPrefKey)

        rustSyncManager.updateEnginePrefs(declined: [], perDeviceSyncEnabled: true)

        XCTAssertNil(profile.prefs.boolForKey(Keys.tabsStateChangedPrefKey))
        XCTAssertNil(profile.prefs.boolForKey(Keys.historyStateChangedPrefKey))
    }

    func testUpdateEnginePrefs_perDevice_seeding_removesSignUpDeclinedEngines() {
        UserDefaults.standard.set(["creditcards"], forKey: "fxa.cwts.declinedSyncEngines")

        rustSyncManager.updateEnginePrefs(declined: [], perDeviceSyncEnabled: true)

        XCTAssertNil(UserDefaults.standard.stringArray(forKey: "fxa.cwts.declinedSyncEngines"))
    }

    func test_applicationDidBecomeActive_updateSignInPrefs() throws {
        rustSyncManager.applicationDidBecomeActive()
        let value = try XCTUnwrap(profile.prefs.boolForKey(PrefsKeys.Sync.signedInFxaAccount))
        XCTAssertFalse(value)
    }

    func test_onRemovedAccount_updatePrefs() throws {
        _ = rustSyncManager.onRemovedAccount()
        let signedInStatus = try XCTUnwrap(profile.prefs.boolForKey(PrefsKeys.Sync.signedInFxaAccount))
        let syncedDevicesCount = try XCTUnwrap(profile.prefs.intForKey(PrefsKeys.Sync.numberOfSyncedDevices))
        XCTAssertFalse(signedInStatus)
        XCTAssertEqual(syncedDevicesCount, 0)
    }
}
