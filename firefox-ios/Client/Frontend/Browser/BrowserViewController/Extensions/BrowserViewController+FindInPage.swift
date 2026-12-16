// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared

extension BrowserViewController {
    func updateFindInPageVisibility(isVisible: Bool, withSearchText searchText: String? = nil) {
        // TODO: The system find interactions close themselves,
        // so we may be able to remove the `isVisible` flag and let the system manage dismissal.
        tabManager.selectedTab?.isFindInPageMode = isVisible && isBottomSearchBar
        useSystemFindInteraction(isVisible: isVisible, withSearchText: searchText)
    }

    private func useSystemFindInteraction(isVisible: Bool, withSearchText searchText: String?) {
        guard let webView = tabManager.selectedTab?.webView else { return }

        if isVisible {
            webView.scrollView.keyboardDismissMode = .none
            webView.isFindInteractionEnabled = true
            webView.findInteraction?.searchText = searchText ?? ""
            webView.findInteraction?.presentFindNavigator(showingReplace: false)
        } else {
            webView.findInteraction?.dismissFindNavigator()
            webView.isFindInteractionEnabled = false
        }
    }
}
