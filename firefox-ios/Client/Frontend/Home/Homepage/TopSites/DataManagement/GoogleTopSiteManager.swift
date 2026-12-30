// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import UIKit
import Storage
import SiteImageView

public protocol GoogleTopSiteManagerProvider: Sendable {
    var pinnedSiteData: Site? { get }
    func shouldAddGoogleTopSite(hasSpace: Bool) -> Bool
    func removeGoogleTopSite(site: Site)
}
// Manage the specific Google top site case
final class GoogleTopSiteManager: GoogleTopSiteManagerProvider {
    enum Constants {
        // US and rest of the world google urls
        static let usUrl = "https://www.google.com/webhp?client=\(SearchPartner.googleUSCode)&channel=ts"
        static let rowUrl = "https://www.google.com/webhp?client=\(SearchPartner.googleROWCode)&channel=ts"

        // URL components shared by the Google top site URLs
        static let host = "www.google.com"
        static let path = "/webhp"
        static let clientQueryName = "client"
        static let channelQueryItem = URLQueryItem(name: "channel", value: "ts")

        // Google favicon
        private static let faviconUrl = URL(string: "https://www.google.com/images/branding/product_ios/3x/gsa_ios_60dp.png")!
        static let faviconResource: SiteResource = .bundleAsset(name: "google", forRemoteResource: faviconUrl)

        // The number of tiles taken by Google top site manager
        static let reservedSpaceCount = 1
    }

    // No Google Top Site, it should be removed, if it already exists for invalid region
    private let invalidRegion = ["CN", "RU", "TR", "KZ", "BY"]
    private let prefs: Prefs
    private var url: String? {
        // Couldn't find a valid region hence returning a nil value for url
        let regionCode = SystemLocaleProvider().regionCode()
        guard !invalidRegion.contains(regionCode) else { return nil }

        // Special case for US
        if regionCode == "US" {
            return Constants.usUrl
        } else {
            return Constants.rowUrl
        }
    }

    var hasAdded: Bool {
        get {
            guard let value = prefs.boolForKey(PrefsKeys.GoogleTopSiteAddedKey) else {
                return false
            }
            return value
        }
        set(value) {
            prefs.setBool(value, forKey: PrefsKeys.GoogleTopSiteAddedKey)
        }
    }

    var isHidden: Bool {
        get {
            guard let value = prefs.boolForKey(PrefsKeys.GoogleTopSiteHideKey) else {
                return false
            }
            return value
        }
        set(value) {
            prefs.setBool(value, forKey: PrefsKeys.GoogleTopSiteHideKey)
        }
    }

    init(prefs: Prefs) {
        self.prefs = prefs
    }

    var pinnedSiteData: Site? {
        guard let url = self.url else { return nil }
        return Self.makePinnedSite(url: url)
    }

    static func makePinnedSite(url: String) -> Site {
        return Site.createPinnedSite(
            url: url,
            title: "Google",
            isGooglePinnedTile: true,
            faviconResource: Constants.faviconResource
        )
    }

    /// The Google top site URL for search-config-v3, using Google's `topsite` partner code. The `client`
    /// parameter is omitted when there is no partner code.
    static func searchConfigV3URL(partnerCode: String?) -> String {
        var components = URLComponents()
        components.scheme = "https"
        components.host = Constants.host
        components.path = Constants.path
        var queryItems: [URLQueryItem] = []
        if let partnerCode, !partnerCode.isEmpty {
            queryItems.append(URLQueryItem(name: Constants.clientQueryName, value: partnerCode))
        }
        queryItems.append(Constants.channelQueryItem)
        components.queryItems = queryItems
        return components.string ?? Constants.rowUrl
    }

    /// Whether the URL is a Google top site URL, regardless of its partner code. This matches both the
    /// search-config-v2 constants and search-config-v3 URLs, which only differ by their `client` value.
    static func isGoogleTopSiteURL(_ urlString: String) -> Bool {
        guard let components = URLComponents(string: urlString) else { return false }
        return components.host == Constants.host
            && components.path == Constants.path
            && components.queryItems?.contains(Constants.channelQueryItem) == true
    }

    // Once Google top site is added, we don't remove unless it's explicitly unpinned
    // Add it when pinned websites are less than max pinned sites
    func shouldAddGoogleTopSite(hasSpace: Bool) -> Bool {
        let shouldShow = !isHidden && pinnedSiteData != nil
        return shouldShow && (hasAdded || hasSpace)
    }

    func removeGoogleTopSite(site: Site) {
        guard case SiteType.pinnedSite(let siteInfo) = site.type,
              siteInfo.isGooglePinnedTile else {
            return
        }

        isHidden = true
    }

    func addGoogleTopSite(sites: inout [Site]) {
        guard let googleSite = pinnedSiteData else { return }
        sites.insert(googleSite, at: 0)
        hasAdded = true
    }
}
