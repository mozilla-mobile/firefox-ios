// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// One incoming import record, already translated from BrowserKit.
struct BrowserDataImportItem: Sendable {
    enum Payload: Sendable {
        /// Data Firefox does not import, such as extensions.
        case unsupported
        /// A supported record that could not be mapped, such as a bookmark link without a URL.
        case invalid
        case bookmark(BrowserTransferBookmark)
    }

    let sourceBrowserName: String?
    let payload: Payload
}

/// Processes one import stream and reports the API outcome separately from Firefox's own processing.
///
/// Records Firefox cannot save, such as invalid records, records over the limit, or failed writes, are skipped.
/// The import still succeeds when at least one record was saved, and fails with `savingFailed` only when none was.
struct BrowserDataImportSession {
    private let bookmarkStorage: BrowserDataBookmarkImportStorage
    /// Bookmarks are kept in memory until the stream ends so their hierarchy can be resolved.
    private let maximumBookmarkCount: Int
    /// Called as soon as the incoming stream ends normally, before any remaining writes finish.
    private let onAPICompletion: @Sendable () -> Void

    init(
        bookmarkStorage: BrowserDataBookmarkImportStorage,
        maximumBookmarkCount: Int = 100_000,
        onAPICompletion: @escaping @Sendable () -> Void = {}
    ) {
        self.bookmarkStorage = bookmarkStorage
        self.maximumBookmarkCount = maximumBookmarkCount
        self.onAPICompletion = onAPICompletion
    }

    /// Returns `nil` when the import was cancelled, which ends the flow without a result. Data received
    /// before a cancellation or error is still saved.
    func run<Records: AsyncSequence>(_ records: Records) async -> BrowserTransferResult?
    where Records.Element == BrowserDataImportItem {
        var sourceName: String?
        var hasConflictingSourceNames = false
        var failure: BrowserTransferResult.FailureReason?
        var hasSkippedRecords = false
        var apiCompleted = false
        var cancelled = false
        var bookmarks: [BrowserTransferBookmark] = []

        do {
            for try await item in records {
                if let name = item.sourceBrowserName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                    if sourceName == nil {
                        sourceName = name
                    } else if name != sourceName {
                        hasConflictingSourceNames = true
                    }
                }

                switch item.payload {
                case .unsupported:
                    continue
                case .invalid:
                    hasSkippedRecords = true
                case .bookmark(let bookmark):
                    guard bookmarks.count < maximumBookmarkCount else {
                        hasSkippedRecords = true
                        continue
                    }
                    bookmarks.append(bookmark)
                }
            }
            if Task.isCancelled {
                cancelled = true
            } else {
                apiCompleted = true
                onAPICompletion()
            }
        } catch {
            if let reason = BrowserDataTransferErrors.failureReason(for: error) {
                failure = failure ?? reason
            } else {
                cancelled = true
            }
        }

        let bookmarkOutcome = await BrowserDataBookmarkImporter(storage: bookmarkStorage)
            .save(bookmarks)
        if (hasSkippedRecords || bookmarkOutcome.failed) && bookmarkOutcome.savedCount == 0 {
            failure = failure ?? .savingFailed
        }
        guard !cancelled else { return nil }

        return BrowserTransferResult(
            apiCompleted: apiCompleted,
            outcome: failure.map { .failure($0) } ?? .success,
            recordCount: bookmarkOutcome.savedCount,
            sourceBrowserName: hasConflictingSourceNames ? nil : sourceName
        )
    }
}
