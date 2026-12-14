// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import WebDataTransfer

@available(iOS 26.4, *)
@MainActor
protocol BrowserDataImporting {
    func requestImport() async
    func importData(
        token: UUID,
        bookmarkStorage: BrowserDataBookmarkImportStorage,
        historyStorage: BrowserDataHistoryImportStorage,
        readingListStorage: BrowserDataReadingListImportStorage
    ) async -> BrowserTransferResult?
}

@available(iOS 26.4, *)
extension BrowserDataImporter: BrowserDataImporting {}

/// Starts and receives browser data imports for one window scene and presents their results there.
@available(iOS 26.4, *)
@MainActor
final class BrowserDataImportHandler {
    private let importer: BrowserDataImporting
    private weak var windowScene: UIWindowScene?
    private let profile: Profile
    private let availability: BrowserDataTransferAvailability
    private let telemetry: BrowserDataImportTelemetry
    private let logger: Logger

    convenience init(
        windowScene: UIWindowScene,
        profile: Profile = AppContainer.shared.resolve(),
        availability: BrowserDataTransferAvailability = BrowserDataTransferAvailability(),
        telemetry: BrowserDataImportTelemetry = BrowserDataImportTelemetry(),
        logger: Logger = DefaultLogger.shared
    ) {
        self.init(
            importer: BrowserDataImporter(scene: windowScene),
            windowScene: windowScene,
            profile: profile,
            availability: availability,
            telemetry: telemetry,
            logger: logger
        )
    }

    init(
        importer: BrowserDataImporting,
        windowScene: UIWindowScene?,
        profile: Profile,
        availability: BrowserDataTransferAvailability,
        telemetry: BrowserDataImportTelemetry,
        logger: Logger = DefaultLogger.shared
    ) {
        self.importer = importer
        self.windowScene = windowScene
        self.profile = profile
        self.availability = availability
        self.telemetry = telemetry
        self.logger = logger
    }

    /// Presents the system sheet for choosing a source browser. The data arrives later through an import activity.
    func startImport() {
        guard availability.isAvailable(.import) else { return }
        Task {
            await importer.requestImport()
        }
    }

    /// Returns the task that receives the data, or `nil` when the activity has no import token.
    @discardableResult
    func receiveImport(from userActivity: NSUserActivity) -> Task<Void, Never>? {
        guard let token = BrowserDataImporter.token(from: userActivity.userInfo) else {
            logger.log("Browser data import activity has no valid token", level: .fatal, category: .lifecycle)
            present(BrowserDataImportAlert.makeFailure())
            return nil
        }

        let bookmarkStorage = PlacesBookmarkImportStorage(places: profile.places)
        let historyStorage = PlacesHistoryImportStorage(places: profile.places)
        let readingListStorage = ReadingListImportStorage(
            readingList: profile.readingList,
            deviceName: UIDevice.current.name
        )
        let backgroundActivity = BrowserDataTransferBackgroundActivity(places: profile.places)
        backgroundActivity.begin()
        return Task {
            let result = await importer.importData(
                token: token,
                bookmarkStorage: bookmarkStorage,
                historyStorage: historyStorage,
                readingListStorage: readingListStorage
            )
            backgroundActivity.end()
            NotificationCenter.default.post(name: .BookmarksUpdated, object: nil)
            NotificationCenter.default.post(name: .TopSitesUpdated, object: nil)
            guard let result else { return }
            record(result)
            present(BrowserDataImportAlert.make(for: result))
        }
    }

    /// Records telemetry for imports Firefox saved. Failures are logged at `.fatal` so they are sent to Sentry
    /// on Beta and Release builds.
    private func record(_ result: BrowserTransferResult) {
        switch result.outcome {
        case .success:
            telemetry.importSucceeded()
            logger.log("Browser data import finished: success", level: .info, category: .lifecycle)
        case .failure(let reason):
            logger.log("Browser data import failed: \(reason)", level: .fatal, category: .lifecycle)
        }
    }

    /// Presents on top of the scene once the app's startup flow has finished, so cold launch results stay visible.
    private func present(_ alert: UIAlertController) {
        AppEventQueue.wait(for: [.startupFlowComplete]) { [weak self] in
            ensureMainThread {
                let windows = self?.windowScene?.windows ?? []
                guard var presenter = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController else {
                    return
                }
                while let presented = presenter.presentedViewController {
                    presenter = presented
                }
                if presenter.isBeingDismissed,
                   let parent = presenter.presentingViewController,
                   let transitionCoordinator = presenter.transitionCoordinator {
                    transitionCoordinator.animate(alongsideTransition: nil) { _ in
                        parent.present(alert, animated: true)
                    }
                } else {
                    presenter.present(alert, animated: true)
                }
            }
        }
    }
}
