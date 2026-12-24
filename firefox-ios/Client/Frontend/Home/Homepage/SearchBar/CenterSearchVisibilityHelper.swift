// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import ToolbarKit

enum CenterSearchVisibilityHelper {
    /// Returns `true` if all requirements to use the Center Search are met:
    /// - The feature flag is enabled
    /// - The user is on the homepage
    /// - The user has their address bar set to top
    /// - The user is on an iPhone
    /// - The user is in portrait orientation
    ///
    /// - Parameters:
    ///   - isCenterSearchEnabled: Whether the feature flag is enabled.
    ///   - isHomepage: Whether the user is on the normal (i.e. not private) homepage.
    ///   - toolbarPosition: The position of the toolbar, which can be set to top or bottom.
    ///   - isPhone: Whether the current device is an iPhone.
    ///   - frameSize: The current frame of the view. This will be used to check for screen orientation (i.e. portrait).
    @MainActor
    static func areFeatureRequirementsMet(
        isCenterSearchEnabled: Bool,
        isHomepage: Bool,
        isAddressBarTop: Bool,
        isPhone: Bool = UIDevice.current.userInterfaceIdiom == .phone,
        frameSize: CGSize,
    ) -> Bool {
        let isPortrait = frameSize.height > frameSize.width

        return isCenterSearchEnabled
               && isHomepage
               && isAddressBarTop
               && isPhone
               && isPortrait
    }

    /// Returns true if the real address bar should be visible on the screen.
    /// - Parameters:
    ///   - areFeatureRequirementsMet: Whether all the Center Search feature preconditions are met.
    ///   - isAddressBarEditing: Whether the user is actively typing in the real address bar.
    ///   - animationStep: Non-nil if the Center Search's embedded proxy bar is currently animating. Animations happen in
    ///                    in two directions (start editing, stop editing) and involve two-part animations (Y translation,
    ///                    crossfade). We hide the address bar depending on the animation step.
    static func shouldShowRealAddressBar(
        areFeatureRequirementsMet: Bool,
        isAddressBarEditing: Bool,
        animationStep: SearchBarState.AnimationStep?
    ) -> Bool {
        // Always show the address bar if requirements of the Center Search feature are not met
        guard areFeatureRequirementsMet else {
            return true
        }

        let isAnimating = animationStep != nil
        let isLastStepStopEditingAnimation = animationStep == .translateDown

        // As long as the Center Search feature requirements are met, we only show the address bar when the user is animating
        // between the proxy and real address bar and when the user is typing in the real address bar.
        // Since we want to start hiding the address bar at the last step of the .stopEditing translation, we also hide it
        // when `isLastStepStopEditingAnimation` == true.
        return (isAddressBarEditing || isAnimating) && !isLastStepStopEditingAnimation
    }

    /// Returns true if the proxy address bar should be visible on the screen.
    /// - Parameters:
    ///   - areFeatureRequirementsMet: Whether all the Center Search feature preconditions are met.
    ///   - isAddressBarEditing: Whether the user is actively typing in the real address bar.
    ///   - isAnimatingCenterSearch: Whether the Center Search's embedded proxy bar is currently animating. Animations happen
    ///                              in two directions (start editing, stop editing) and involve two animation parts (Y
    ///                              translation, crossfade).
    static func shouldShowProxyBar(
        areFeatureRequirementsMet: Bool,
        isAddressBarEditing: Bool
    ) -> Bool {
        // Never show the proxy bar if requirements of the Center Search feature are not met
        guard areFeatureRequirementsMet else {
            return false
        }

        // As long as the Center Search feature requirements are met, we show the proxy bar in the homepage as long as the
        // user is not actively typing in the real address bar.
        return !isAddressBarEditing
    }

    /// The Center Search can only be embedded when the user is on an iPhone in portrait orientation.
    @MainActor
    static func isOrientationCompatibleWithCenterSearch(givenSize size: CGSize) -> Bool {
        return size.height > size.width
    }
}
