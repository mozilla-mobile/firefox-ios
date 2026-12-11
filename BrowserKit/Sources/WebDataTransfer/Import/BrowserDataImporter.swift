// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import BrowserKit
import UIKit

@available(iOS 26.4, *)
@MainActor
public final class BrowserDataImporter {
    let manager: BEBrowserDataImportManager

    public init(scene: UIWindowScene) {
        manager = BEBrowserDataImportManager(scene: scene)
    }

    public func requestImport() async {
        _ = try? await manager.requestImport(for: BEImportMetadata(supportForImportFromFiles: false))
    }

    public static func token(from userInfo: [AnyHashable: Any]?) -> UUID? {
        return userInfo?[BEBrowserDataImportManager.importTokenUserInfoKey] as? UUID
    }

    /// Receives and saves the data for one import activity. Returns `nil` when the import was cancelled.
    public func importData(
        token: UUID,
        bookmarkStorage: BrowserDataBookmarkImportStorage,
        historyStorage: BrowserDataHistoryImportStorage,
        readingListStorage: BrowserDataReadingListImportStorage
    ) async -> BrowserTransferResult? {
        return await Self.importData(
            from: manager.importBrowserData(token: token),
            bookmarkStorage: bookmarkStorage,
            historyStorage: historyStorage,
            readingListStorage: readingListStorage
        )
    }

    static func importData(
        from records: AsyncThrowingStream<BEBrowserData, Error>,
        bookmarkStorage: BrowserDataBookmarkImportStorage,
        historyStorage: BrowserDataHistoryImportStorage,
        readingListStorage: BrowserDataReadingListImportStorage
    ) async -> BrowserTransferResult? {
        let session = BrowserDataImportSession(
            bookmarkStorage: bookmarkStorage,
            historyStorage: historyStorage,
            readingListStorage: readingListStorage
        )
        return await session.run(records.map(Self.item(for:)))
    }

    nonisolated static func item(for record: BEBrowserData) -> BrowserDataImportItem {
        let payload: BrowserDataImportItem.Payload
        switch record {
        case let bookmark as BEBrowserDataBookmark:
            payload = BrowserTransferBookmark(
                sourceIdentifier: bookmark.identifier,
                parentIdentifier: bookmark.parentIdentifier,
                isFolder: bookmark.isFolder,
                title: bookmark.title,
                url: bookmark.url
            ).map { .bookmark($0) } ?? .invalid
        case let visit as BEBrowserDataHistoryVisit:
            payload = .historyVisit(BrowserTransferHistoryVisit(
                url: visit.url,
                title: visit.title,
                visitDate: visit.dateOfLastVisit
            ))
        case let readingListItem as BEBrowserDataReadingListItem:
            payload = .readingListItem(BrowserTransferReadingListItem(
                url: readingListItem.url,
                title: readingListItem.title,
                lastVisitDate: readingListItem.dateOfLastVisit
            ))
        default:
            payload = .unsupported
        }
        return BrowserDataImportItem(sourceBrowserName: record.sourceApplicationLocalizedName, payload: payload)
    }
}
