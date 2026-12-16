// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// The URLFormatter is used to ensure we properly format given URL entered by a user.
/// The formatted URL is then input by the Client inside the SecurityManager to determine
/// if the BrowsingContext can be navigated to. If no formatted URL is found, then we make
/// a search with the entry as a search term.
public protocol URLFormatter {
    /// Try to get a URL from a user entry
    /// - Parameter entry: The text entered in the URL bar by the user
    /// - Returns: The formatted URL if we could format it. If this is nil, we should make
    /// a search term out of the entry instead.
    func getURL(entry: String) -> URL?
}

public final class DefaultURLFormatter: URLFormatter {
    private var securityManager: SecurityManager

    public init(securityManager: SecurityManager = DefaultSecurityManager()) {
        self.securityManager = securityManager
    }

    private var urlAllowed: CharacterSet {
        let allowed = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:/?#[]@!$&'()*+,;=%"
        return CharacterSet(charactersIn: allowed)
    }

    public func getURL(entry: String) -> URL? {
        let entry = entry.trimmingCharacters(in: .whitespacesAndNewlines)

        // If it's an Internal URL no formatting should happen
        if let url = URL(string: entry), WKInternalURL.isValid(url: url) {
            return URL(string: entry)
        }

        // If the entry is `localhost` then navigate to it
        if let localHostURL = handleLocalHost(with: entry) {
            return localHostURL
        }

        // If the entry has a scheme, make sure it's safe then navigate to it
        if let schemeURL = handleWithScheme(with: entry) {
            return schemeURL
        }

        // If there's no scheme in the entry, try to format it as a URL
        return handleNoScheme(with: entry)
    }

    // Add exception of `localhost` to copy default desktop FF setting:
    // "browser.fixup.domainwhitelist.localhost" = true;
    private func handleLocalHost(with entry: String) -> URL? {
        if URL(string: "http://\(entry)")?.host?.localizedCaseInsensitiveContains("localhost") ?? false {
            return URL(string: "http://\(entry)")
        }
        return nil
    }

    // Handle the entry if it has a scheme, make sure it's safe before browsing to it
    private func handleWithScheme(with entry: String) -> URL? {
        // Check if the URL includes a scheme
        guard let url = handleURL(with: entry), url.scheme != nil else { return nil }

        // A scheme-less entry with a port (e.g. `mozilla.org:8080`) parses with the host as its scheme
        let isHostWithPort = url.host == nil && entry.range(of: "\\b:[0-9]{1,5}", options: .regularExpression) != nil
        if isHostWithPort { return nil }

        // An explicit http(s) scheme means the user typed a URL, so any host that parses is accepted.
        // `URL` doesn't validate bracketed hosts, so those must be real IPv6 addresses.
        if let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            guard let host = url.host,
                  !host.isEmpty,
                  !host.contains(where: \.isWhitespace),
                  !host.contains(":") || isIPv6Address(host) else {
                return nil
            }
        }

        // Only allow this URL if it's safe
        let browsingContext = BrowsingContext(type: .internalNavigation, url: url)
        if securityManager.canNavigateWith(browsingContext: browsingContext) == .allowed {
            return url
        } else {
            return nil
        }
    }

    private func isIPv4Address(_ host: String) -> Bool {
        var address = in_addr()
        return inet_pton(AF_INET, host, &address) == 1
    }

    private func isIPv6Address(_ host: String) -> Bool {
        var address = in6_addr()
        return inet_pton(AF_INET6, host, &address) == 1
    }

    private func handleURL(with entry: String) -> URL? {
        // Per Apple docs, for apps linked on or after iOS 17 and aligned OS versions, URL parsing has updated
        // from the obsolete RFC 1738/1808 parsing to the same RFC 3986 parsing as URLComponents.
        // iOS 17+, URL automatically percent- and IDNA-encodes invalid characters to help create a valid URL.

        if #available(iOS 17, *) {
            return URL(string: entry)
        } else {
            let hasHTTPScheme = entry.hasPrefix("http://") || entry.hasPrefix("https://")
            guard !hasHTTPScheme else { return URL(string: entry) ?? percentEncodedHTTPURL(from: entry) }

            // FXIOS-14375 - Manually add percent encoding since it's not handled by URL(string:) in < iOS 17
            guard let escapedURL = entry.addingPercentEncoding(withAllowedCharacters: urlAllowed) else {
                return nil
            }
            guard let finalURL = URL(string: escapedURL), schemeIsValid(for: finalURL) else { return nil }
            return finalURL
        }
    }

    /// Percent-encodes the path, query and fragment of an http(s) entry, leaving the scheme and
    /// authority untouched so entries with an invalid host (e.g. `http:// shouldfail.com`) still fail.
    /// This is only being used before iOS 17, where URL is not capable of doing so itself.
    /// Eventually we should be able to get rid of this function.
    func percentEncodedHTTPURL(from entry: String) -> URL? {
        guard let schemeEnd = entry.range(of: "://")?.upperBound else { return nil }
        let authorityEnd = entry[schemeEnd...].firstIndex(where: { "/?#".contains($0) }) ?? entry.endIndex
        let rest = entry[authorityEnd...]
        guard let encodedRest = rest.addingPercentEncoding(withAllowedCharacters: urlAllowed) else { return nil }
        return URL(string: String(entry[..<authorityEnd]) + encodedRest)
    }

    /**
     Returns whether the URL's scheme is one of those listed on the official list of URI schemes.
     This only accepts permanent schemes: historical and provisional schemes are not accepted.
     */
    func schemeIsValid(for url: URL) -> Bool {
        guard let scheme = url.scheme else { return false }
        return SchemesDefinition.permanentURISchemes.contains(scheme.lowercased())
               && url.absoluteString.lowercased() != scheme + ":"
    }

    // Handle the entry if it has no scheme
    private func handleNoScheme(with entry: String) -> URL? {
        if entry.contains(" ") { return nil }

        // A bracketed IPv6 address (e.g. `[::1]:8080/path`) is unambiguous
        if entry.hasPrefix("["),
           let url = URL(string: "http://\(entry)"),
           let host = url.host,
           isIPv6Address(host) {
            return url
        }

        // Make sure there's at least one "." in the host. This means
        // we'll allow single-word searches (e.g., "foo") at the expense
        // of breaking single-word hosts without a scheme
        if !entry.contains(".") { return nil }

        // If entry is a valid floating point number, don't fixup
        if Double(entry) != nil {
            return nil
        }

        // A numeric host must be a full IPv4 address (e.g. not `127.1` or `1.2.3`), any other host
        // must end with a suffix from the Public Suffix List
        guard let maybeUrl = URL(string: "http://\(entry.lowercased())"), let host = maybeUrl.host else { return nil }
        let isNumericHost = host.trimmingCharacters(in: CharacterSet(charactersIn: "0123456789.")).isEmpty
        if isNumericHost ? !isIPv4Address(host) : maybeUrl.publicSuffix == nil {
            return nil
        }

        // Make sure entry only has allowed characters in it
        guard let escapedURL = entry.addingPercentEncoding(withAllowedCharacters: urlAllowed) else {
            return nil
        }

        // We're going to prepend "http://" only if it's not already present
        let finalURL = escapedURL.hasPrefix("http://") || escapedURL.hasPrefix("https://") ? escapedURL : "http://\(escapedURL)"

        // If there is a host, return this formatted as a URL
        if let url = URL(string: finalURL), url.host != nil {
            return url
        }

        return nil
    }
}
