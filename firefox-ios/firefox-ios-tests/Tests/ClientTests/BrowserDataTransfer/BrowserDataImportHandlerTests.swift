// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import BrowserKit
import Common
import Glean
import TestKit
import WebDataTransfer
import XCTest

@testable import Client

@MainActor
final class BrowserDataImportHandlerTests: XCTestCase {
    private var logger: MockLogger!
    private var gleanWrapper: MockGleanWrapper!

    override func setUp() async throws {
        try await super.setUp()
        DependencyHelperMock().bootstrapDependencies()
        logger = MockLogger()
        gleanWrapper = MockGleanWrapper()
    }

    override func tearDown() async throws {
        logger = nil
        gleanWrapper = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testReceiveImport_activityWithoutToken_logsFatal() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let importer = MockBrowserDataImporter(result: nil)
        let subject = makeSubject(importer: importer)

        let task = subject.receiveImport(from: NSUserActivity(activityType: "BEBrowserDataExchangeImportActivity"))

        XCTAssertNil(task)
        XCTAssertTrue(importer.receivedTokens.isEmpty)
        XCTAssertEqual(logger.savedMessage, "Browser data import activity has no valid token")
        XCTAssertEqual(logger.savedLevel, .fatal)
    }

    func testReceiveImport_activityWithToken_importsWithThatTokenAndLogsOutcome() async throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let token = UUID()
        let importer = MockBrowserDataImporter(
            result: BrowserTransferResult(apiCompleted: true, outcome: .success, recordCount: 0)
        )
        let subject = makeSubject(importer: importer)

        await subject.receiveImport(from: importActivity(token: token))?.value

        XCTAssertEqual(importer.receivedTokens, [token])
        XCTAssertEqual(logger.savedMessage, "Browser data import finished: success")
        XCTAssertEqual(logger.savedLevel, .info)
    }

    func testReceiveImport_failedImport_logsFatalWithReason() async throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let importer = MockBrowserDataImporter(
            result: BrowserTransferResult(apiCompleted: true, outcome: .failure(.savingFailed), recordCount: 0)
        )
        let subject = makeSubject(importer: importer)

        await subject.receiveImport(from: importActivity(token: UUID()))?.value

        XCTAssertEqual(logger.savedMessage, "Browser data import failed: savingFailed")
        XCTAssertEqual(logger.savedLevel, .fatal)
    }

    func testReceiveImport_successfulImport_recordsImportSuccessful() async throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let importer = MockBrowserDataImporter(
            result: BrowserTransferResult(apiCompleted: true, outcome: .success, recordCount: 1)
        )
        let subject = makeSubject(importer: importer)

        await subject.receiveImport(from: importActivity(token: UUID()))?.value

        let savedMetric = try XCTUnwrap(gleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)
        XCTAssert(savedMetric === GleanMetrics.BrowserDataTransfer.importSuccessful)
        XCTAssertEqual(gleanWrapper.recordEventNoExtraCalled, 1)
    }

    func testReceiveImport_failedImportAfterAPICompletion_recordsNothing() async throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let importer = MockBrowserDataImporter(
            result: BrowserTransferResult(apiCompleted: true, outcome: .failure(.savingFailed), recordCount: 0)
        )
        let subject = makeSubject(importer: importer)

        await subject.receiveImport(from: importActivity(token: UUID()))?.value

        XCTAssertTrue(gleanWrapper.savedEvents.isEmpty)
    }

    func testReceiveImport_cancelledImport_recordsNothing() async throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let subject = makeSubject(importer: MockBrowserDataImporter(result: nil))

        await subject.receiveImport(from: importActivity(token: UUID()))?.value

        XCTAssertTrue(gleanWrapper.savedEvents.isEmpty)
    }

    func testReceiveImport_cancelledImport_logsNothing() async throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let importer = MockBrowserDataImporter(result: nil)
        let subject = makeSubject(importer: importer)

        await subject.receiveImport(from: importActivity(token: UUID()))?.value

        XCTAssertEqual(importer.receivedTokens.count, 1)
        XCTAssertNil(logger.savedMessage)
    }

    func testStartImport_available_requestsImport() async throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let importer = MockBrowserDataImporter(result: nil)
        let requested = expectation(description: "import requested")
        importer.onRequestImport = { requested.fulfill() }
        let subject = makeSubject(importer: importer)

        subject.startImport()

        await fulfillment(of: [requested], timeout: 1)
        XCTAssertEqual(importer.requestImportCount, 1)
    }

    func testStartImport_unavailable_doesNotRequestImport() async throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let importer = MockBrowserDataImporter(result: nil)
        let subject = makeSubject(importer: importer, availability: availability(isImportEnabled: false))

        subject.startImport()

        XCTAssertEqual(importer.requestImportCount, 0)
    }

    func testActivityHandler_exportActivityInWindowScene_isConsumedWithoutBeingIgnored() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let scene = try windowScene()
        let subject = BrowserDataTransferActivityHandler(availability: availability(), logger: logger)

        XCTAssertTrue(subject.handle(NSUserActivity(activityType: "BEBrowserDataExchangeExportActivity"), in: scene))
        XCTAssertNil(logger.savedMessage)
    }

    func testActivityHandler_importHandler_isReusedForTheScene() throws {
        guard #available(iOS 26.4, *) else { throw XCTSkip("Requires iOS 26.4") }
        let scene = try windowScene()
        let subject = BrowserDataTransferActivityHandler(availability: availability(), logger: logger)

        XCTAssertTrue(subject.importHandler(for: scene) === subject.importHandler(for: scene))
    }

    @available(iOS 26.4, *)
    private func importActivity(token: UUID) -> NSUserActivity {
        let activity = NSUserActivity(activityType: "BEBrowserDataExchangeImportActivity")
        activity.userInfo = [BEBrowserDataImportManager.importTokenUserInfoKey: token]
        return activity
    }

    @available(iOS 26.4, *)
    private func makeSubject(
        importer: MockBrowserDataImporter,
        availability: BrowserDataTransferAvailability? = nil
    ) -> BrowserDataImportHandler {
        return BrowserDataImportHandler(
            importer: importer,
            windowScene: nil,
            profile: makeProfile(),
            availability: availability ?? self.availability(),
            telemetry: BrowserDataImportTelemetry(gleanWrapper: gleanWrapper),
            logger: logger
        )
    }

    private func windowScene() throws -> UIWindowScene {
        return try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    }

    private func availability(isImportEnabled: Bool = true) -> BrowserDataTransferAvailability {
        let featureFlags = MockNimbusFeatureFlags()
        featureFlags.enabledFlags = isImportEnabled ? [.browserDataImport, .browserDataExport] : [.browserDataExport]
        return BrowserDataTransferAvailability(
            featureFlags: featureFlags,
            isOperatingSystemSupported: true,
            isEligibleBuild: true,
            registeredActivityTypes: [
                "BEBrowserDataExchangeImportActivity",
                "BEBrowserDataExchangeExportActivity"
            ],
            implementedDirections: [.import, .export]
        )
    }
}

@available(iOS 26.4, *)
@MainActor
private final class MockBrowserDataImporter: BrowserDataImporting {
    private let result: BrowserTransferResult?
    private(set) var receivedTokens: [UUID] = []
    private(set) var requestImportCount = 0
    var onRequestImport: (() -> Void)?

    init(result: BrowserTransferResult?) {
        self.result = result
    }

    func requestImport() async {
        requestImportCount += 1
        onRequestImport?()
    }

    func importData(
        token: UUID,
        bookmarkStorage: BrowserDataBookmarkImportStorage,
        historyStorage: BrowserDataHistoryImportStorage,
        readingListStorage: BrowserDataReadingListImportStorage
    ) async -> BrowserTransferResult? {
        receivedTokens.append(token)
        return result
    }
}
