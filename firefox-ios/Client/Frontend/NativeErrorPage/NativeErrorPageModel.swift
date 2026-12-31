// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import X509

struct NativeErrorPageModel {
    enum Button {
        case tryAgain
        case goBack
    }

    struct Advanced {
        let summary: String
        let details: [String]
        let proceedTitle: String?
        let date: String
    }

    let imageName: String
    let title: String
    let description: String
    let errorCode: String
    let primaryButton: Button
    let advanced: Advanced?
}

extension NativeErrorPageModel {
    init(errorPage: NativeErrorPageURL, now: Date = Date()) {
        let appName = AppName.shortName.description
        let host = errorPage.originalURL.host ?? errorPage.originalURL.absoluteString

        switch errorPage.type {
        case .noInternet:
            self = Self.noInternetPage(errorPage: errorPage)
        case .noResponse:
            self = Self.noResponsePage(errorPage: errorPage, host: host)
        case .vpn:
            self = Self.vpnPage(errorPage: errorPage)
        case .badCert:
            self = Self.badCertPage(errorPage: errorPage, now: now)
        case .certBadDomain:
            self = Self.certBadDomainPage(errorPage: errorPage, appName: appName, host: host, now: now)
        case .certUnknownIssuer:
            self = Self.certUnknownIssuerPage(errorPage: errorPage, host: host, now: now)
        case .certExpired:
            self = Self.certExpiredPage(errorPage: errorPage, appName: appName, now: now)
        case .certNotYetValid:
            self = Self.certNotYetValidPage(errorPage: errorPage, appName: appName, now: now)
        // TODO: Wayback will get its own page once it's redesigned
        case .generic, .wayback:
            self = Self.genericPage(errorPage: errorPage, appName: appName, host: host)
        }
    }

    private static func noInternetPage(errorPage: NativeErrorPageURL) -> NativeErrorPageModel {
        return NativeErrorPageModel(
            imageName: ImageIdentifiers.NativeErrorPage.kitErrorExclamationMark,
            title: .NativeErrorPage.NoInternet.TitleLabel,
            description: .NativeErrorPage.NoInternet.Description,
            errorCode: String(format: .NativeErrorPage.ErrorCodeLabel, NativeErrorPageCodeMapper.name(for: errorPage)),
            primaryButton: .tryAgain,
            advanced: nil
        )
    }

    private static func noResponsePage(errorPage: NativeErrorPageURL, host: String) -> NativeErrorPageModel {
        return NativeErrorPageModel(
            imageName: ImageIdentifiers.NativeErrorPage.kitErrorExclamationMark,
            title: .NativeErrorPage.NoResponse.TitleLabel,
            description: String(format: .NativeErrorPage.NoResponse.Description, host),
            errorCode: String(format: .NativeErrorPage.ErrorCodeLabel, NativeErrorPageCodeMapper.name(for: errorPage)),
            primaryButton: .tryAgain,
            advanced: nil
        )
    }

    private static func vpnPage(errorPage: NativeErrorPageURL) -> NativeErrorPageModel {
        return NativeErrorPageModel(
            imageName: ImageIdentifiers.NativeErrorPage.kitErrorExclamationMark,
            title: .VPN.ErrorPage.Title,
            description: .VPN.ErrorPage.Body,
            errorCode: String(format: .NativeErrorPage.ErrorCodeLabel, NativeErrorPageCodeMapper.name(for: errorPage)),
            primaryButton: .tryAgain,
            advanced: nil
        )
    }

    private static func genericPage(
        errorPage: NativeErrorPageURL,
        appName: String,
        host: String
    ) -> NativeErrorPageModel {
        return NativeErrorPageModel(
            imageName: ImageIdentifiers.NativeErrorPage.kitErrorExclamationMark,
            title: .NativeErrorPage.Generic.TitleLabel,
            description: String(format: .NativeErrorPage.Generic.Description, appName, host),
            errorCode: String(format: .NativeErrorPage.ErrorCodeLabel, NativeErrorPageCodeMapper.name(for: errorPage)),
            primaryButton: .tryAgain,
            advanced: nil
        )
    }

    private static func badCertPage(errorPage: NativeErrorPageURL, now: Date) -> NativeErrorPageModel {
        return securityPage(
            errorPage: errorPage,
            now: now,
            description: .NativeErrorPage.Security.BadCert.Description,
            summary: .NativeErrorPage.Security.Advanced.Summary,
            details: [.NativeErrorPage.Security.BadCert.NetworkTip]
        )
    }

    private static func certBadDomainPage(
        errorPage: NativeErrorPageURL,
        appName: String,
        host: String,
        now: Date
    ) -> NativeErrorPageModel {
        return securityPage(
            errorPage: errorPage,
            now: now,
            description: .NativeErrorPage.Security.BadCert.BadDomain.Description,
            summary: .NativeErrorPage.Security.Advanced.Summary,
            details: [
                String(format: .NativeErrorPage.Security.BadCert.NotValidForSite, appName, host),
                .NativeErrorPage.Security.BadCert.NetworkTip
            ]
        )
    }

    private static func certUnknownIssuerPage(
        errorPage: NativeErrorPageURL,
        host: String,
        now: Date
    ) -> NativeErrorPageModel {
        return securityPage(
            errorPage: errorPage,
            now: now,
            description: .NativeErrorPage.Security.BadCert.Description,
            summary: String(format: .NativeErrorPage.Security.BadCert.InvalidCertificate.Summary, host),
            details: [.NativeErrorPage.Security.BadCert.NetworkTip]
        )
    }

    private static func certExpiredPage(
        errorPage: NativeErrorPageURL,
        appName: String,
        now: Date
    ) -> NativeErrorPageModel {
        let summary: String
        if let data = errorPage.certificateData, let certificate = try? Certificate(derEncoded: Array(data)) {
            summary = String(
                format: .NativeErrorPage.Security.BadCert.Expired.Summary,
                appName,
                DateFormatter.localizedString(from: certificate.notValidAfter, dateStyle: .none, timeStyle: .short),
                DateFormatter.localizedString(from: certificate.notValidAfter, dateStyle: .short, timeStyle: .none)
            )
        } else {
            summary = .NativeErrorPage.Security.Advanced.Summary
        }

        return securityPage(
            errorPage: errorPage,
            now: now,
            description: .NativeErrorPage.Security.BadCert.Description,
            summary: summary,
            details: [
                String(
                    format: .NativeErrorPage.Security.BadCert.DeviceClock,
                    DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .short),
                    DateFormatter.localizedString(from: now, dateStyle: .short, timeStyle: .none)
                )
            ]
        )
    }

    private static func certNotYetValidPage(
        errorPage: NativeErrorPageURL,
        appName: String,
        now: Date
    ) -> NativeErrorPageModel {
        let summary: String
        if let data = errorPage.certificateData, let certificate = try? Certificate(derEncoded: Array(data)) {
            summary = String(
                format: .NativeErrorPage.Security.BadCert.NotYetValid.Summary,
                appName,
                DateFormatter.localizedString(from: certificate.notValidBefore, dateStyle: .none, timeStyle: .short),
                DateFormatter.localizedString(from: certificate.notValidBefore, dateStyle: .short, timeStyle: .none)
            )
        } else {
            summary = .NativeErrorPage.Security.Advanced.Summary
        }

        return securityPage(
            errorPage: errorPage,
            now: now,
            description: .NativeErrorPage.Security.BadCert.Description,
            summary: summary,
            details: [
                String(
                    format: .NativeErrorPage.Security.BadCert.DeviceClock,
                    DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .short),
                    DateFormatter.localizedString(from: now, dateStyle: .short, timeStyle: .none)
                )
            ]
        )
    }

    private static func securityPage(
        errorPage: NativeErrorPageURL,
        now: Date,
        description: String,
        summary: String,
        details: [String]
    ) -> NativeErrorPageModel {
        let dateFormatter = DateFormatter()
        dateFormatter.setLocalizedDateFormatFromTemplate("EEEdMMMyjmmssz")

        return NativeErrorPageModel(
            imageName: ImageIdentifiers.NativeErrorPage.kitErrorExclamationMark,
            title: .NativeErrorPage.Security.TitleLabel,
            description: description,
            errorCode: String(format: .NativeErrorPage.ErrorCodeLabel, NativeErrorPageCodeMapper.name(for: errorPage)),
            primaryButton: .goBack,
            advanced: Advanced(
                summary: summary,
                details: details,
                proceedTitle: errorPage.certificateData == nil
                    ? nil
                    : .NativeErrorPage.Security.Advanced.ProceedButton,
                date: dateFormatter.string(from: now)
            )
        )
    }
}
