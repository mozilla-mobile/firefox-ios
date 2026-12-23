// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit

enum HomepageUX {
    // Shadow
    static let shadowRadius: CGFloat = 4
    static let shadowOffset = CGSize(width: 0, height: 2)
    static let shadowOpacity: Float = 1 // shadow opacity set to 0.16 through shadowDefault themed color

    // General
    static let generalCornerRadius: CGFloat = 8
    static let generalBorderWidth: CGFloat = 0.5

    // Top sites
    static let topSiteIconSize = CGSize(width: 36, height: 36)
    static let imageBackgroundSize = CGSize(width: 60, height: 60)
    static let fallbackFaviconSize = CGSize(width: 36, height: 36)

    // Center Search
    static let centerSearchBarHeight: CGFloat = 54
    static let centerSearchBarSwapDuration: TimeInterval = 0.1
    static let centerSearchBarTapAnimationDuration: TimeInterval = 0.25
    static let centerSearchBarSpringDamping: CGFloat = 0.9

    // Center Search constraint priorities
    // The numbers aren't so important as that these 3 priorities have increasing precedence over each other. Otherwise, we
    // will have competing priorities that cannot be satisfied and unpredictable behaviour during our Center Search
    // animations.
    /// The constraint between the proxy bar and the diffable data source placeholder SearchBarCell
    static let centerSearchEmbeddedBarSearchCellConstraintPriority = UILayoutPriority(800)
    /// The constraint between the proxy bar and the top of the homepage. When the SearchBarCell scrolls off the top of the
    /// homepage, this constraint takes over and keeps the proxy bar anchored to the top of the HomepageViewController.
    static let centerSearchEmbeddedBarHomepageTopSafeAreaPriority = UILayoutPriority(900)
    /// The constraint between the proxy bar and the top of the BVC's safe area, plus some padding. This constraint has the
    /// highest precedence for when the proxy bar animates off the top of the HomepageViewController and up into the space
    /// occupied by the top-placement real address bar.
    static let centerSearchEmbeddedBarBrowserTopSafeAreaPriority = UILayoutPriority(1000)
}
