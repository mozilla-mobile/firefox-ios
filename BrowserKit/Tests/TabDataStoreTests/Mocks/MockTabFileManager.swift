// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
@testable import TabDataStore

final class MockTabFileManager: TabFileManager, @unchecked Sendable {
    var primaryDirectoryURL: URL?
    var backupDirectoryURL: URL?
    var tabSessionDataDirectoryCalledCount = 0
    var windowDataDirectoryCalledCount = 0
    var pathContents: [URL]?
    var directoryContents: [URL: [URL]]?
    var contentsOfDirectoryCalledCount = 0
    var windowData: WindowData?
    var windowDataByPath: [URL: WindowData]?
    var readError: Error?
    var writeError: Error?
    var failingWriteURLs = Set<URL>()
    var onWriteWindowData: ((WindowData, URL) -> Void)?
    var onReadWindowData: ((URL) -> Void)?
    var onRemoveFileAt: ((URL) -> Void)?
    var onWindowDataDirectory: (() -> Void)?
    var getWindowDataFromPathCalledCount = 0
    var writeWindowDataCalledCount = 0
    var fileExistsCalledCount = 0
    var createDirectoryAtPathCalledCount = 0
    var copyItemCalledCount = 0
    var fileExists = false
    var removeFileAtCalledCount = 0
    var removeAllFilesAtCalledCount = 0
    var removeFileAtPathCalledCount = 0

    func tabSessionDataDirectory() -> URL? {
        tabSessionDataDirectoryCalledCount += 1
        return primaryDirectoryURL
    }

    func windowDataDirectory(isBackup: Bool) -> URL? {
        windowDataDirectoryCalledCount += 1
        onWindowDataDirectory?()
        if isBackup {
            return backupDirectoryURL
        }
        return primaryDirectoryURL
    }

    func contentsOfDirectory(at path: URL) -> [URL] {
        contentsOfDirectoryCalledCount += 1
        return directoryContents?[directoryKey(for: path)] ?? pathContents ?? []
    }

    func copyItem(at sourceURL: URL, to destinationURL: URL) throws {
        copyItemCalledCount += 1
        if let windowDataByPath {
            self.windowDataByPath?[destinationURL] = windowDataByPath[sourceURL]
        }
    }

    func removeAllFilesAt(directory: URL) {
        removeAllFilesAtCalledCount += 1
    }

    func removeFileAt(path: URL) {
        removeFileAtPathCalledCount += 1
        windowDataByPath?[path] = nil
        let directory = directoryKey(for: path.deletingLastPathComponent())
        directoryContents?[directory]?.removeAll { $0 == path }
        onRemoveFileAt?(path)
    }

    func fileExists(atPath pathURL: URL) -> Bool {
        fileExistsCalledCount += 1
        return fileExists
    }

    func createDirectoryAtPath(path: URL) {
        createDirectoryAtPathCalledCount += 1
    }

    func getWindowDataFromPath(path: URL) throws -> WindowData? {
        getWindowDataFromPathCalledCount += 1
        if let readError { throw readError }
        defer { onReadWindowData?(path) }
        if let windowDataByPath { return windowDataByPath[path] }
        return windowData
    }

    private func directoryKey(for url: URL) -> URL {
        directoryContents?.keys.first { $0.standardizedFileURL.path == url.standardizedFileURL.path } ?? url
    }

    func writeWindowData(windowData: WindowData, to url: URL) throws {
        writeWindowDataCalledCount += 1
        if let writeError { throw writeError }
        if failingWriteURLs.contains(url) { throw CocoaError(.fileWriteUnknown) }
        self.windowData = windowData
        if windowDataByPath != nil { windowDataByPath?[url] = windowData }
        let directory = directoryKey(for: url.deletingLastPathComponent())
        if directoryContents != nil, directoryContents?[directory]?.contains(url) != true {
            directoryContents?[directory, default: []].append(url)
        }
        onWriteWindowData?(windowData, url)
    }
}
