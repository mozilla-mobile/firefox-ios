// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// iOS moves an app's data to a new `Containers/Data/Application/<id>` folder on every update or reinstall,
/// so a file URL saved earlier (for example a bookmark to a file in Downloads) points at a folder that is gone.
/// This helper finds the same file inside the app's current container.
public enum AppContainerFileHelper {
    private static let containerPath = ["Containers", "Data", "Application"]

    /// Returns `fileURL` moved into `homeDirectory`, the app's current container, keeping the query and fragment.
    /// Returns nil when `fileURL` is not a file URL inside another app container.
    public static func relocatedURL(for fileURL: URL, inAppContainer homeDirectory: URL) -> URL? {
        let fileComponents = fileURL.pathComponents
        let homeComponents = homeDirectory.standardizedFileURL.pathComponents
        guard fileURL.isFileURL,
              homeDirectory.isFileURL,
              let identifierIndex = containerIdentifierIndex(in: fileComponents),
              identifierIndex < fileComponents.count - 1,
              containerIdentifierIndex(in: homeComponents) == homeComponents.count - 1,
              fileComponents[identifierIndex] != homeComponents.last
        else { return nil }

        var relocatedURL = homeDirectory
        for component in fileComponents[(identifierIndex + 1)...] {
            relocatedURL.appendPathComponent(component)
        }

        guard var relocatedComponents = URLComponents(url: relocatedURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let originalComponents = URLComponents(url: fileURL, resolvingAgainstBaseURL: false)
        relocatedComponents.percentEncodedQuery = originalComponents?.percentEncodedQuery
        relocatedComponents.percentEncodedFragment = originalComponents?.percentEncodedFragment
        return relocatedComponents.url
    }

    /// Index of the container identifier that follows `Containers/Data/Application` in a file path.
    private static func containerIdentifierIndex(in pathComponents: [String]) -> Int? {
        guard pathComponents.count > containerPath.count else { return nil }
        for start in 0..<(pathComponents.count - containerPath.count)
        where Array(pathComponents[start..<(start + containerPath.count)]) == containerPath {
            return start + containerPath.count
        }
        return nil
    }
}
