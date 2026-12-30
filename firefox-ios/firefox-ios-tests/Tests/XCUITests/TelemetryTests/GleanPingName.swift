// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

/// Names of the pings the app uploads, as they appear in the upload path `/submit/<app>/<name>/<version>/<id>`.
enum GleanPingName: String {
    // Built into Glean
    case baseline = "baseline"
    case metrics = "metrics"
    case events = "events"
    case deletionRequest = "deletion-request"
    case health = "health"

    // Defined in `Client/Glean/pings.yaml`
    case topsitesImpression = "topsites-impression"
    case firstSession = "first-session"
    case installation = "installation"
    case fxAccounts = "fx-accounts"
    case fxSuggest = "fx-suggest"
    case dauReporting = "dau-reporting"
    case usageReporting = "usage-reporting"
    case onboardingOptOut = "onboarding-opt-out"
    case usageDeletionRequest = "usage-deletion-request"
    case nimbus = "nimbus"
    case onboarding = "onboarding"
    case brokenSiteReport = "broken-site-report"

    // Built into Sync
    case addressesSync = "addresses-sync"
    case bookmarksSync = "bookmarks-sync"
    case creditCardsSync = "creditcards-sync"
    case historySync = "history-sync"
    case loginsSync = "logins-sync"
    case sync = "sync"
    case tabsSync = "tabs-sync"

    // Built into Nimbus
    case nimbusTargetingContext = "nimbus-targeting-context"

    // Built into MozillaRustComponents
    case rustComponentError = "rust-component-errors"

    // New or unhandled pings.
    case unhandled
}
