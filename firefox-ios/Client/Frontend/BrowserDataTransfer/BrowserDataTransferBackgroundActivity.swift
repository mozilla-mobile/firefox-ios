// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Storage
import UIKit

/// Keeps the app running while a browser data transfer uses Places. Transfers span the handoff between browsers, so
/// Firefox can move to the background, where the profile closes Places. Places is reopened when the transfer starts,
/// adapters reopen it before each access, and it is closed again at the end if the app is no longer active.
@MainActor
final class BrowserDataTransferBackgroundActivity {
    private let places: RustPlaces
    private var taskID: UIBackgroundTaskIdentifier = .invalid

    init(places: RustPlaces) {
        self.places = places
    }

    func begin() {
        taskID = UIApplication.shared.beginBackgroundTask(withName: "BrowserDataTransfer") { [weak self] in
            self?.end()
        }
        _ = places.reopenIfClosed()
    }

    func end() {
        guard taskID != .invalid else { return }
        if UIApplication.shared.applicationState != .active {
            _ = places.forceClose()
        }
        UIApplication.shared.endBackgroundTask(taskID)
        taskID = .invalid
    }
}
