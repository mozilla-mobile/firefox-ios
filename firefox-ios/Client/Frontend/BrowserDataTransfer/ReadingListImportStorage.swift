// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Shared
import Storage
import WebDataTransfer

/// Adds imported reading list items. Saving uses `INSERT OR REPLACE`, so URLs that are already saved are skipped to
/// keep their unread, favorite, and archived state. The reading list has no visit date, so `lastVisitDate` is not kept.
struct ReadingListImportStorage: BrowserDataReadingListImportStorage {
    struct SaveError: Error {}

    private let readingList: ReadingList
    private let deviceName: String

    init(readingList: ReadingList, deviceName: String) {
        self.readingList = readingList
        self.deviceName = deviceName
    }

    func addItem(_ item: BrowserTransferReadingListItem) async throws -> Bool {
        let url = item.url.absoluteString
        guard await Self.result(of: readingList.getRecordWithURL(url)).isFailure else { return false }
        let created = await Self.result(of: readingList.createRecordWithURL(url, title: item.title, addedBy: deviceName))
        guard created.isSuccess else { throw SaveError() }
        return true
    }

    private static func result<T>(of deferred: Deferred<Maybe<T>>) async -> Maybe<T> {
        return await withCheckedContinuation { continuation in
            deferred.upon { continuation.resume(returning: $0) }
        }
    }
}
