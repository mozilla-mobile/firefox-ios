// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// Firefox history storage used by imports.
public protocol BrowserDataHistoryImportStorage: Sendable {
    /// Records one visit at its original time.
    func addVisit(_ visit: BrowserTransferHistoryVisit) async throws
}
