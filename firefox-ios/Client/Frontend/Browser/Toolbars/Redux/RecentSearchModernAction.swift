// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Redux

enum RecentSearchModernAction: ModernAction {
    /// The user submitted a search term from the address bar to load the search request.
    case didSubmitSearchTerm(searchURL: URL, searchTerm: String, isPrivateMode: Bool)
}
