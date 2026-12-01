// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import MozillaAppServices
import Shared
import Storage
import WebDataTransfer

/// Writes skip the per-item `BookmarksUpdated` notification; the import posts one when it ends.
struct PlacesBookmarkImportStorage: BrowserDataBookmarkImportStorage {
    private let places: RustPlaces
    private let importDate: Date

    init(places: RustPlaces, importDate: Date = Date()) {
        self.places = places
        self.importDate = importDate
    }

    func createImportFolder() async throws -> String {
        let title = Self.folderTitle(date: importDate)
        return try await createFolder(title: title, parentID: BookmarkRoots.MobileFolderGUID)
    }

    func createFolder(title: String, parentID: String) async throws -> String {
        return try await withCheckedThrowingContinuation { continuation in
            places.withWriter({ connection in
                try connection.createFolder(parentGUID: parentID, title: title, position: nil)
            }, completion: { result in
                continuation.resume(with: result)
            })
        }
    }

    func createBookmark(url: URL, title: String, parentID: String) async throws {
        _ = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<GUID, Error>) in
            places.withWriter({ connection in
                try connection.createBookmark(parentGUID: parentID, url: url.absoluteString, title: title, position: nil)
            }, completion: { result in
                continuation.resume(with: result)
            })
        }
    }

    static func folderTitle(date: Date) -> String {
        let dateText = DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .short)
        return String(format: .BrowserDataTransfer.ImportedBookmarksFolder.Title, dateText)
    }
}
