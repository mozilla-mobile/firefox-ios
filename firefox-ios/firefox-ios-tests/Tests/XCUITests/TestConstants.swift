// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

enum TestPages {
    static let exampleHTML = "test-example.html"
    static let exampleDomainsHTML = "test-example-domains.html"
    static let mozillaOrg = "test-mozilla-org.html"
    static let findInPage = "find-in-page-test.html"
    static let mozillaBook = "test-mozilla-book.html"
    static let cookieStore = "test-cookie-store.html"
    static let windowOpenOnTap = "test-window-open-on-tap.html"
    static let trackers = "test-trackers.html"
    static let advertisingTrackerOnly = "test-trackers-ads.html"
    static let adPlacements = "test-ads.html"
}

enum TestLabels {
    static let exampleDomain = "Example Domain"
    static let exampleDomains = "Example Domains"
    static let mozillaBook = "The Book of Mozilla"
    static let trackers = "Tracker test page"
    static let adPlacementsContent = "Ad test article content"
    static let adPlacements = ["Ad top placement", "Ad skyscraper placement"]
}

enum TestFirefoxSuggest {
    static let sponsoredQuery = "walmart"
    static let partialSponsoredQuery = "walm"
    static let sponsoredTitle = "Shop Now & Save At Walmart"
}
