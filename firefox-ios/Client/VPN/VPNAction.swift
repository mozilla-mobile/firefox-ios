// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Redux

enum VPNModernAction: ModernAction, Equatable {
    case start
    case stop
    case changeLocation(countryCode: String)
    case refreshUsage
    /// Dispatched on app foreground; only refetches once the stored reset date has passed.
    case refreshUsageIfResetDue
    case resetVPNAtLaunch
    /// Restarts the VPN if it was on when the app was closed. Tab restore and deeplinks wait on `.vpnReconnect`.
    case reconnectAtLaunch
    // App lifecycle events that pause and resume pass rotation.
    case appDidEnterBackground
    case appDidBecomeActive
    // User choices from the VPN alerts. Each one turns the VPN off.
    case continueWithoutVPN(alertType: VPNAlertType)
    case closeThisTab(alertType: VPNAlertType)
    case closeAllTabs(alertType: VPNAlertType)
    // User choices from the launch reconnect failure alert. Each one unblocks browsing without the VPN.
    case launchReconnectContinueWithoutVPN
    case launchReconnectCloseAllTabs
}

/// Shows a VPN alert in the window the action is dispatched for.
enum VPNAlertModernAction: ModernAction {
    case showFailureAlert
    case showDataLimitAlert(dataLimitBytes: Int64)
    case showLocationUnavailableAlert
    case showConnectionFailedAlert
    case showLaunchReconnectFailedAlert
}
