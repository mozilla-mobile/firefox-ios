// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

struct TabDisplayModel: Equatable {
    var isPrivateMode: Bool
    var tabs: [TabModel]
    var normalTabsCount: String
    var privateTabsCount: String
    var undoCloseType: ToastType?
    var enableDeleteTabsButton: Bool
    var tabGroups: [TabGroup] = []
    var selectedTabGroupID: TabGroupID?
    var otherWindowTabGroupIDs: Set<TabGroupID> = []
}
