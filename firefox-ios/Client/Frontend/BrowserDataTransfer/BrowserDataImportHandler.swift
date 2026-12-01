// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import UIKit
import WebDataTransfer

@available(iOS 26.4, *)
@MainActor
protocol BrowserDataImporting {
    func importData(
        token: UUID,
        bookmarkStorage: BrowserDataBookmarkImportStorage,
        onAPICompletion: @escaping @Sendable () -> Void
    ) async -> BrowserTransferResult?
}

@available(iOS 26.4, *)
extension BrowserDataImporter: BrowserDataImporting {}

/// Receives browser data imports for one window scene.
@available(iOS 26.4, *)
@MainActor
final class BrowserDataImportHandler {
    private let importer: BrowserDataImporting
    private let profile: Profile
    private let logger: Logger

    convenience init(
        windowScene: UIWindowScene,
        profile: Profile = AppContainer.shared.resolve(),
        logger: Logger = DefaultLogger.shared
    ) {
        self.init(importer: BrowserDataImporter(scene: windowScene), profile: profile, logger: logger)
    }

    init(importer: BrowserDataImporting, profile: Profile, logger: Logger = DefaultLogger.shared) {
        self.importer = importer
        self.profile = profile
        self.logger = logger
    }

    /// Returns the task that receives the data, or `nil` when the activity has no import token.
    @discardableResult
    func receiveImport(from userActivity: NSUserActivity) -> Task<Void, Never>? {
        guard let token = BrowserDataImporter.token(from: userActivity.userInfo) else {
            logger.log("Browser data import activity has no valid token", level: .warning, category: .lifecycle)
            return nil
        }

        let bookmarkStorage = PlacesBookmarkImportStorage(places: profile.places)
        return Task {
            let imported = await importer.importData(token: token, bookmarkStorage: bookmarkStorage, onAPICompletion: {})
            guard let result = imported else { return }
            logger.log("Browser data import finished: \(result.outcome)", level: .info, category: .lifecycle)
        }
    }
}
