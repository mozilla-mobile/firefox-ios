// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// Firefox bookmark storage used by imports. Every created item gets a fresh Firefox identifier.
public protocol BrowserDataBookmarkImportStorage: Sendable {
    /// Creates the container folder for one import in the mobile bookmarks root and returns its identifier.
    func createImportFolder() async throws -> String
    /// Creates a folder inside `parentID` and returns its identifier.
    func createFolder(title: String, parentID: String) async throws -> String
    func createBookmark(url: URL, title: String, parentID: String) async throws
}

/// Saves the bookmarks of one import into a fresh container folder, preserving their hierarchy.
struct BrowserDataBookmarkImporter {
    struct Outcome: Equatable {
        let savedCount: Int
        let failed: Bool
    }

    let storage: BrowserDataBookmarkImportStorage

    func save(_ bookmarks: [BrowserTransferBookmark]) async -> Outcome {
        guard !bookmarks.isEmpty else { return Outcome(savedCount: 0, failed: false) }

        let containerID: String
        do {
            containerID = try await storage.createImportFolder()
        } catch {
            return Outcome(savedCount: 0, failed: true)
        }

        var firefoxIDs: [String: String] = [:]
        var failedSourceIDs = Set<String>()
        var savedCount = 0
        for (bookmark, parentSourceID) in Self.creationOrder(bookmarks) {
            if let parentSourceID, failedSourceIDs.contains(parentSourceID) {
                failedSourceIDs.insert(bookmark.sourceIdentifier)
                continue
            }
            let parentID = parentSourceID.flatMap { firefoxIDs[$0] } ?? containerID
            do {
                switch bookmark.kind {
                case .folder:
                    firefoxIDs[bookmark.sourceIdentifier] = try await storage.createFolder(
                        title: bookmark.title,
                        parentID: parentID
                    )
                case .link(let url):
                    try await storage.createBookmark(url: url, title: bookmark.title, parentID: parentID)
                }
                savedCount += 1
            } catch {
                failedSourceIDs.insert(bookmark.sourceIdentifier)
            }
        }
        return Outcome(savedCount: savedCount, failed: !failedSourceIDs.isEmpty)
    }

    /// Orders bookmarks so every folder comes before its contents, keeping the received order among siblings.
    /// Items whose parent is missing, is not a folder, or forms a cycle move to the import container (`nil` parent).
    /// Later items reusing an identifier are dropped.
    static func creationOrder(
        _ bookmarks: [BrowserTransferBookmark]
    ) -> [(bookmark: BrowserTransferBookmark, parentSourceID: String?)] {
        var unique: [BrowserTransferBookmark] = []
        var byID: [String: BrowserTransferBookmark] = [:]
        for bookmark in bookmarks where byID[bookmark.sourceIdentifier] == nil {
            byID[bookmark.sourceIdentifier] = bookmark
            unique.append(bookmark)
        }

        var children: [String: [BrowserTransferBookmark]] = [:]
        var validParentIDs: [String: String] = [:]
        var roots: [BrowserTransferBookmark] = []
        for bookmark in unique {
            if let parentID = bookmark.parentIdentifier,
               parentID != bookmark.sourceIdentifier,
               byID[parentID]?.kind == .folder {
                children[parentID, default: []].append(bookmark)
                validParentIDs[bookmark.sourceIdentifier] = parentID
            } else {
                roots.append(bookmark)
            }
        }

        var ordered: [(bookmark: BrowserTransferBookmark, parentSourceID: String?)] = []
        var visited = Set<String>()
        func visit(_ root: BrowserTransferBookmark) {
            var stack: [(bookmark: BrowserTransferBookmark, parentSourceID: String?)] = [(root, nil)]
            while let (bookmark, parentSourceID) = stack.popLast() {
                guard visited.insert(bookmark.sourceIdentifier).inserted else { continue }
                ordered.append((bookmark, parentSourceID))
                for child in (children[bookmark.sourceIdentifier] ?? []).reversed() {
                    stack.append((child, bookmark.sourceIdentifier))
                }
            }
        }

        roots.forEach(visit)
        // Anything left is in or below a parent cycle. Walk up to a cycle member and move it to the container,
        // so its descendants keep their parents.
        for bookmark in unique where !visited.contains(bookmark.sourceIdentifier) {
            var cycleMember = bookmark
            var seen: Set<String> = [bookmark.sourceIdentifier]
            while let parentID = validParentIDs[cycleMember.sourceIdentifier],
                  seen.insert(parentID).inserted,
                  let parent = byID[parentID] {
                cycleMember = parent
            }
            visit(cycleMember)
        }
        return ordered
    }
}
