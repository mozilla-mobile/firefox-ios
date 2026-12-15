// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Shared
import XCTest

@testable import Client

#if MOZ_CHANNEL_beta || MOZ_CHANNEL_developer
/// Tests the installation debug setting / UI test injection flags properly reset installation keychain/UserDefaults values.
@MainActor
final class InstallationFlowPreparerTests: XCTestCase {
    private var installationPrefs: MockProfilePrefs!
    private var mockHistoryStore: MockPreparerHistoryStore!

    override func setUp() async throws {
        try await super.setUp()
        installationPrefs = MockProfilePrefs()
        installationPrefs.setBool(true, forKey: PrefsKeys.installationProcessedKey)
        mockHistoryStore = MockPreparerHistoryStore()
    }

    override func tearDown() async throws {
        installationPrefs = nil
        mockHistoryStore = nil
        try await super.tearDown()
    }

    func testPrepareNewInstallation_clearsHistoryAndMarksInstallationUnprocessed() throws {
        mockHistoryStore.value = InstallationHistory(installCounter: 4, lastSeenDate: Date())

        let subject = createSubject()
        try subject.prepare(.newInstallation)

        XCTAssertEqual(mockHistoryStore.resetCalled, 1)
        XCTAssertNil(mockHistoryStore.value)
        XCTAssertEqual(installationPrefs.boolForKey(PrefsKeys.installationProcessedKey), false)
    }

    func testPrepareReinstall_keepsHistoryAndMarksInstallationUnprocessed() throws {
        let history = InstallationHistory(installCounter: 4, lastSeenDate: Date(timeIntervalSince1970: 60))
        mockHistoryStore.value = history

        let subject = createSubject()
        try subject.prepare(.reinstall)

        XCTAssertEqual(mockHistoryStore.resetCalled, 0)
        XCTAssertEqual(mockHistoryStore.value, history)
        XCTAssertEqual(installationPrefs.boolForKey(PrefsKeys.installationProcessedKey), false)
    }

    func testPrepareReinstall_withoutValidHistory_throwsAndKeepsInstallationProcessed() {
        let subject = createSubject()

        for isCorrupt in [false, true] {
            mockHistoryStore.isCorrupt = isCorrupt

            XCTAssertThrowsError(try subject.prepare(.reinstall)) { error in
                XCTAssertEqual(error as? InstallationFlowPreparer.PreparationError, .historyMissing)
            }
            XCTAssertEqual(installationPrefs.boolForKey(PrefsKeys.installationProcessedKey), true)
        }
    }

    func testPrepare_whenKeychainFails_throwsAndKeepsInstallationProcessed() {
        mockHistoryStore.error = InstallationHistoryError.invalidValue
        let subject = createSubject()

        XCTAssertThrowsError(try subject.prepare(.newInstallation))
        XCTAssertThrowsError(try subject.prepare(.reinstall))
        XCTAssertEqual(installationPrefs.boolForKey(PrefsKeys.installationProcessedKey), true)
    }

    private func createSubject() -> InstallationFlowPreparer {
        return InstallationFlowPreparer(
            historyStore: mockHistoryStore,
            installationPrefs: installationPrefs
        )
    }
}

@MainActor
private final class MockPreparerHistoryStore: InstallationHistoryStoring {
    var value: InstallationHistory?
    var isCorrupt = false
    var error: Error?
    private(set) var resetCalled = 0

    func load() throws -> InstallationHistoryState {
        if let error { throw error }
        if isCorrupt { return .corrupt }
        if let value { return .valid(value) }
        return .missing
    }

    func save(_ history: InstallationHistory) throws {
        XCTFail("Preparing an installation flow must not save history")
    }

    func resetForTesting() throws {
        resetCalled += 1
        if let error { throw error }
        value = nil
    }
}
#endif
