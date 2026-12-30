// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import UIKit
import Common
import Shared
import VPNKit

/// Shared code for the VPN debug actions
class VPNDebugSetting: HiddenSetting {
    fileprivate let prefs: Prefs = { return (AppContainer.shared.resolve() as Profile).prefs }()
    fileprivate let creator: VPNAuthCreating
    private weak var presenter: SettingsTableViewController?

    init(
        settings: SettingsTableViewController,
        creator: VPNAuthCreating = VPNAuthCreator(telemetry: DefaultVPNTelemetry())
    ) {
        self.creator = creator
        self.presenter = settings
        super.init(settings: settings)
    }

    /// Title shown in the alert.
    var alertTitle: String { "VPN" }

    /// Runs against the configured auth service and returns a success message.
    func perform(with service: VPNAuthenticating) async throws -> String {
        fatalError("Subclasses must override perform(with:)")
    }

    override func onClick(_ navigationController: UINavigationController?) {
        guard let service = creator.makeAuthService(using: prefs) else {
            present(title: alertTitle, message: "Failed to create auth service (App Attest unsupported?).")
            return
        }

        Task { @MainActor in
            do {
                present(title: "\(alertTitle) ✅", message: try await perform(with: service))
            } catch {
                present(title: "\(alertTitle) ❌", message: "\(error)")
            }
        }
    }

    func attributedTitle(_ text: String) -> NSAttributedString? {
        guard let theme else { return nil }
        return NSAttributedString(
            string: text,
            attributes: [NSAttributedString.Key.foregroundColor: theme.colors.textPrimary]
        )
    }

    /// Summary of a DSJ, highlighting what changed against a previous one
    func summary(of session: VPNDeviceSession?, comparedTo previous: VPNDeviceSession?) -> String {
        guard let session else { return "No session stored." }

        let claims = Self.decodeClaims(session.deviceSessionJwt)
        let device = claims["sub"] as? String ?? "?"

        var lines = ["device (sub): \(device)"]
        if let issuedAt = claims["iat"] as? TimeInterval {
            lines.append("issued (iat): \(Self.format(msSinceEpoch: Int64(issuedAt * 1000)))")
        }

        if let previous {
            let previousClaims = Self.decodeClaims(previous.deviceSessionJwt)
            let previousDevice = previousClaims["sub"] as? String ?? "?"
            let changed = session.deviceSessionJwt != previous.deviceSessionJwt
            // The DSJ has no `jti`, so its payload is fully determined by (sub, iat, exp): an
            // identical token within the same second is normal
            let sameSecond = (claims["iat"] as? TimeInterval) == (previousClaims["iat"] as? TimeInterval)
            if changed {
                lines.append("token changed: YES")
            } else if sameSecond {
                lines.append("token changed: no — same iat second (expected, DSJ has no jti)")
            } else {
                lines.append("token changed: NO ⚠️")
            }
            lines.append("device kept: \(device == previousDevice ? "YES" : "NO ⚠️")")
        }

        lines.append("expires: \(Self.format(msSinceEpoch: session.expiresAtMilliseconds))")
        lines.append("renew after: \(Self.format(msSinceEpoch: session.renewAfterMilliseconds))")
        lines.append("needs renewal now: \(session.needsRenewal() ? "YES" : "no")")
        return lines.joined(separator: "\n")
    }

    /// Decodes the JWT payload for DISPLAY ONLY — no signature verification. Debug use only.
    fileprivate static func decodeClaims(_ jwt: String) -> [String: Any] {
        let parts = jwt.split(separator: ".")
        guard parts.count > 1 else { return [:] }

        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)

        guard let data = Data(base64Encoded: base64),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return claims
    }

    fileprivate static func format(msSinceEpoch: Int64) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(msSinceEpoch) / 1000))
    }

    @MainActor
    fileprivate func present(title: String, message: String) {
        guard let presenter, presenter.viewIfLoaded?.window != nil else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        presenter.present(alert, animated: true)
    }
}

/// Runs the full auth flow: cached DSJ, else assertion refresh, else full attestation.
final class TriggerVPNAttestationSetting: VPNDebugSetting {
    override var title: NSAttributedString? { attributedTitle("VPN: Authenticate") }
    override var alertTitle: String { "VPN Authenticate" }

    override func perform(with service: VPNAuthenticating) async throws -> String {
        let before = service.currentSession()
        _ = try await service.authenticate()
        return summary(of: service.currentSession(), comparedTo: before)
    }
}

/// Forces an assertion-based refresh, bypassing the cached DSJ short-circuit.
final class RefreshVPNSessionSetting: VPNDebugSetting {
    override var title: NSAttributedString? { attributedTitle("VPN: Refresh (Assertion)") }
    override var alertTitle: String { "VPN Refresh" }

    override func perform(with service: VPNAuthenticating) async throws -> String {
        let before = service.currentSession()
        _ = try await service.refresh()
        return summary(of: service.currentSession(), comparedTo: before)
    }
}

/// Exchanges the current DSJ for a short-lived proxy token (vpnJWT).
final class FetchVPNProxyTokenSetting: VPNDebugSetting {
    override var title: NSAttributedString? { attributedTitle("VPN: Fetch Proxy Token") }
    override var alertTitle: String { "VPN Proxy Token" }

    override func onClick(_ navigationController: UINavigationController?) {
        guard let service = creator.makeProxyTokenService(using: prefs) else {
            present(title: alertTitle, message: "Failed to create proxy token service.")
            return
        }

        Task { @MainActor in
            do {
                let pass = try await service.fetchProxyPass()
                present(title: "\(alertTitle) ✅", message: Self.describe(pass))
            } catch VPNAuthError.noStoredSession {
                present(title: "\(alertTitle) ❌",
                        message: "No stored session. Run Authenticate first.\n\nStrict mode: this button never enrolls.")
            } catch {
                present(title: "\(alertTitle) ❌", message: "\(error)")
            }
        }
    }

    private static func describe(_ pass: VPNProxyPass) -> String {
        let claims = decodeClaims(pass.bearerToken)
        // Falls back to the signature tail, which is the only part that differs between two
        // otherwise-identical tokens.
        let identifier = claims["jti"] as? String
            ?? String(pass.bearerToken.split(separator: ".").last ?? "?")

        var lines = ["token id: \(identifier.prefix(12))…"]
        if let exp = claims["exp"] as? TimeInterval {
            // No TTL is sent; Guardian drops 600s to ~180s once the DSJ is past renewAfter.
            let remaining = Int(exp - Date().timeIntervalSince1970)
            lines.append("expires in: \(remaining)s")
            if remaining <= 180 {
                lines.append("(short TTL — DSJ is past renewAfter)")
            }
            lines.append("expires: \(format(msSinceEpoch: Int64(exp * 1000)))")
        }
        lines.append("subject: \(claims["sub"] as? String ?? "?")")
        lines.append("audience: \(claims["aud"] as? String ?? "?")")
        return lines.joined(separator: "\n")
    }
}

/// Clears the stored session and attestation key so the next run performs a full enrollment.
final class ClearVPNSessionSetting: VPNDebugSetting {
    override var title: NSAttributedString? { attributedTitle("VPN: Clear Session & Key ⚠️") }
    override var alertTitle: String { "VPN Reset" }

    override func perform(with service: VPNAuthenticating) async throws -> String {
        try service.reset()
        return "Cleared stored DSJ and App Attest key."
    }
}

/// Shows the VPN failure alert through the same Redux path `VPNMiddleware` uses.
final class ShowVPNFailureAlertSetting: HiddenSetting {
    override var title: NSAttributedString? {
        guard let theme else { return nil }
        return NSAttributedString(
            string: "VPN: Show Failure Alert",
            attributes: [NSAttributedString.Key.foregroundColor: theme.colors.textPrimary]
        )
    }

    override func onClick(_ navigationController: UINavigationController?) {
        store.dispatch(VPNAlertModernAction.showFailureAlert, forWindowUUID: settings.windowUUID)
    }
}

/// Shows the VPN data limit alert through the same Redux path `VPNMiddleware` uses.
final class ShowVPNDataLimitAlertSetting: HiddenSetting {
    // Arbitrary 5 GB limit
    private let dataLimitBytes: Int64 = 5 * 1024 * 1024 * 1024

    override var title: NSAttributedString? {
        guard let theme else { return nil }
        return NSAttributedString(
            string: "VPN: Show Data Limit Alert",
            attributes: [NSAttributedString.Key.foregroundColor: theme.colors.textPrimary]
        )
    }

    override func onClick(_ navigationController: UINavigationController?) {
        store.dispatch(
            VPNAlertModernAction.showDataLimitAlert(dataLimitBytes: dataLimitBytes),
            forWindowUUID: settings.windowUUID
        )
    }
}

// TODO: FXIOS-17399 Remove simulateQuotaExceeded debug hook after testing
/// Makes the next VPN proxy token request throw `quotaExceeded`, as if Guardian returned 429.
/// Token and usage requests then stay exhausted for two minutes, so the normal reset flow runs afterwards.
final class SimulateVPNQuotaExceededSetting: HiddenSetting {
    private let prefs: Prefs = { return (AppContainer.shared.resolve() as Profile).prefs }()

    override var title: NSAttributedString? {
        guard let theme else { return nil }
        return NSAttributedString(
            string: "VPN: Simulate Quota Exceeded on Next Rotation",
            attributes: [NSAttributedString.Key.foregroundColor: theme.colors.textPrimary]
        )
    }

    override func onClick(_ navigationController: UINavigationController?) {
        prefs.setBool(true, forKey: PrefsKeys.VPNSettings.simulateQuotaExceeded)

        let alert = UIAlertController(
            title: "VPN Quota Exceeded Armed",
            message: "The next proxy token request (rotation or VPN start) will fail with quotaExceeded. "
                + "Usage stays exhausted for 2 minutes; afterwards, foreground the app to refetch real usage.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        settings.present(alert, animated: true)
    }
}

/// Shows the VPN location unavailable alert through the same Redux path `VPNMiddleware` uses.
final class ShowVPNLocationUnavailableAlertSetting: HiddenSetting {
    override var title: NSAttributedString? {
        guard let theme else { return nil }
        return NSAttributedString(
            string: "VPN: Show Location Unavailable Alert",
            attributes: [NSAttributedString.Key.foregroundColor: theme.colors.textPrimary]
        )
    }

    override func onClick(_ navigationController: UINavigationController?) {
        store.dispatch(VPNAlertModernAction.showLocationUnavailableAlert, forWindowUUID: settings.windowUUID)
    }
}

/// Shows the VPN connection failed alert through the same Redux path `VPNMiddleware` uses.
final class ShowVPNConnectionFailedAlertSetting: HiddenSetting {
    override var title: NSAttributedString? {
        guard let theme else { return nil }
        return NSAttributedString(
            string: "VPN: Show Connection Failed Alert",
            attributes: [NSAttributedString.Key.foregroundColor: theme.colors.textPrimary]
        )
    }

    override func onClick(_ navigationController: UINavigationController?) {
        store.dispatch(VPNAlertModernAction.showConnectionFailedAlert, forWindowUUID: settings.windowUUID)
    }
}

// TODO: FXIOS-17399 Remove simulated VPN failure debug hooks after testing
/// Makes the next VPN connection or location switch fail before requesting a pass.
final class SimulateVPNConnectionFailureSetting: HiddenSetting {
    private let prefs: Prefs = { return (AppContainer.shared.resolve() as Profile).prefs }()

    override var title: NSAttributedString? {
        guard let theme else { return nil }
        return NSAttributedString(
            string: "VPN: Fail Next Connection",
            attributes: [NSAttributedString.Key.foregroundColor: theme.colors.textPrimary]
        )
    }

    override func onClick(_ navigationController: UINavigationController?) {
        prefs.setBool(true, forKey: PrefsKeys.VPNSettings.simulateConnectionFailure)

        let alert = UIAlertController(
            title: "VPN Connection Failure Armed",
            message: "The next VPN connection or location switch will fail.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        settings.present(alert, animated: true)
    }
}

/// Shows the VPN status pill on the next foreground, without waiting for the inactivity threshold.
final class SkipVPNStatusPillInactivityThresholdSetting: HiddenSetting {
    override var title: NSAttributedString? {
        guard let theme else { return nil }
        return NSAttributedString(
            string: "VPN: Show Status Pill on Next Foreground",
            attributes: [NSAttributedString.Key.foregroundColor: theme.colors.textPrimary]
        )
    }

    override func onClick(_ navigationController: UINavigationController?) {
        VPNStatusPillPresenter.skipNextInactivityThreshold = true
    }
}

// TODO: FXIOS-17399 Remove simulated VPN failure debug hooks after testing
/// Makes the next VPN location switch, while the VPN is on, fall back to the recommended server.
final class SimulateVPNLocationFallbackSetting: HiddenSetting {
    private let prefs: Prefs = { return (AppContainer.shared.resolve() as Profile).prefs }()

    override var title: NSAttributedString? {
        guard let theme else { return nil }
        return NSAttributedString(
            string: "VPN: Fall Back on Next Location Switch",
            attributes: [NSAttributedString.Key.foregroundColor: theme.colors.textPrimary]
        )
    }

    override func onClick(_ navigationController: UINavigationController?) {
        prefs.setBool(true, forKey: PrefsKeys.VPNSettings.simulateLocationFallback)

        let alert = UIAlertController(
            title: "VPN Location Fallback Armed",
            message: "The next VPN location switch will fall back to the recommended server.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        settings.present(alert, animated: true)
    }
}
