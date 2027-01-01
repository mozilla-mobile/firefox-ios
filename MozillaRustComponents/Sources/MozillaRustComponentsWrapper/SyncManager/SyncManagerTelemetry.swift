/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */

import Foundation
import Glean

typealias SyncMetrics = GleanMetrics.SyncV2
typealias LoginsMetrics = GleanMetrics.LoginsSyncV2
typealias BookmarksMetrics = GleanMetrics.BookmarksSyncV2
typealias HistoryMetrics = GleanMetrics.HistorySyncV2
typealias CreditcardsMetrics = GleanMetrics.CreditcardsSyncV2
typealias AddressesMetrics = GleanMetrics.AddressesSyncV2
typealias TabsMetrics = GleanMetrics.TabsSyncV2

enum SupportedEngines: String {
    case History = "history"
    case Bookmarks = "bookmarks"
    case Logins = "passwords"
    case CreditCards = "creditcards"
    case Addresses = "addresses"
    case Tabs = "tabs"
}

enum TelemetryReportingError: Error {
    case InvalidEngine(message: String)
    case UnsupportedEngine(message: String)
}

func processSyncTelemetry(syncTelemetry: RustSyncTelemetryPing,
                          submitGlobalPing: (NoReasonCodes?) -> Void = GleanMetrics.Pings.shared.sync.submit,
                          submitHistoryPing: (NoReasonCodes?) -> Void = GleanMetrics.Pings.shared.historySync.submit,
                          submitBookmarksPing: (NoReasonCodes?) -> Void
                              = GleanMetrics.Pings.shared.bookmarksSync.submit,
                          submitLoginsPing: (NoReasonCodes?) -> Void
                              = GleanMetrics.Pings.shared.loginsSync.submit,
                          submitCreditCardsPing: (NoReasonCodes?) -> Void
                              = GleanMetrics.Pings.shared.creditcardsSync.submit,
                          submitAddressesPing: (NoReasonCodes?) -> Void
                              = GleanMetrics.Pings.shared.addressesSync.submit,
                          submitTabsPing: (NoReasonCodes?) -> Void = GleanMetrics.Pings.shared.tabsSync.submit) throws
{
    for syncInfo in syncTelemetry.syncs {
        _ = SyncMetrics.syncUuid.generateAndSet()

        if let failureReason = syncInfo.failureReason {
            recordFailureReason(reason: failureReason,
                                failureReasonMetric: SyncMetrics.failureReason)
        }

        for engineInfo in syncInfo.engines {
            switch engineInfo.name {
            case SupportedEngines.Bookmarks.rawValue:
                try individualBookmarksSync(ping: syncTelemetry, engineInfo: engineInfo)
                submitBookmarksPing(nil)
            case SupportedEngines.History.rawValue:
                try individualHistorySync(ping: syncTelemetry, engineInfo: engineInfo)
                submitHistoryPing(nil)
            case SupportedEngines.Logins.rawValue:
                try individualLoginsSync(ping: syncTelemetry, engineInfo: engineInfo)
                submitLoginsPing(nil)
            case SupportedEngines.CreditCards.rawValue:
                try individualCreditCardsSync(ping: syncTelemetry, engineInfo: engineInfo)
                submitCreditCardsPing(nil)
            case SupportedEngines.Addresses.rawValue:
                try individualAddressesSync(ping: syncTelemetry, engineInfo: engineInfo)
                submitAddressesPing(nil)
            case SupportedEngines.Tabs.rawValue:
                try individualTabsSync(ping: syncTelemetry, engineInfo: engineInfo)
                submitTabsPing(nil)
            default:
                // Previously when we encountered an unsupported engine we threw an error.
                // This was problematic because it prevented other engines queued after the
                // unsupported engine from reporting metrics. For now we will do nothing.
                // See FXIOS-14438
                assertionFailure(
                    "Error: attempting to process telemetry for unsupported sync engine")
                break
            }
        }
        submitGlobalPing(nil)
    }
}

private func individualLoginsSync(ping: RustSyncTelemetryPing, engineInfo: EngineInfo) throws {
    guard engineInfo.name == SupportedEngines.Logins.rawValue else {
        let message = "Expected 'passwords', got \(engineInfo.name)"
        throw TelemetryReportingError.InvalidEngine(message: message)
    }

    let base = BaseGleanSyncPing.fromEngineInfo(uid: ping.uid, info: engineInfo)
    LoginsMetrics.uid.set(base.uid)
    if let deviceId = ping.deviceId {
        LoginsMetrics.hashedDeviceId.set(deviceId)
    }
    LoginsMetrics.startedAt.set(base.startedAt)
    LoginsMetrics.finishedAt.set(base.finishedAt)

    if base.applied > 0 {
        LoginsMetrics.incoming["applied"].add(base.applied)
    }

    if base.failedToApply > 0 {
        LoginsMetrics.incoming["failed_to_apply"].add(base.failedToApply)
    }

    if base.reconciled > 0 {
        LoginsMetrics.incoming["reconciled"].add(base.reconciled)
    }

    if base.uploaded > 0 {
        LoginsMetrics.outgoing["uploaded"].add(base.uploaded)
    }

    if base.failedToUpload > 0 {
        LoginsMetrics.outgoing["failed_to_upload"].add(base.failedToUpload)
    }

    if base.outgoingBatches > 0 {
        LoginsMetrics.outgoingBatches.add(base.outgoingBatches)
    }

    if let reason = base.failureReason {
        recordFailureReason(reason: reason,
                            failureReasonMetric: LoginsMetrics.failureReason)
    }
}

private func individualBookmarksSync(ping: RustSyncTelemetryPing, engineInfo: EngineInfo) throws {
    guard engineInfo.name == SupportedEngines.Bookmarks.rawValue else {
        let message = "Expected 'bookmarks', got \(engineInfo.name)"
        throw TelemetryReportingError.InvalidEngine(message: message)
    }

    let base = BaseGleanSyncPing.fromEngineInfo(uid: ping.uid, info: engineInfo)
    BookmarksMetrics.uid.set(base.uid)
    if let deviceId = ping.deviceId {
        BookmarksMetrics.hashedDeviceId.set(deviceId)
    }
    BookmarksMetrics.startedAt.set(base.startedAt)
    BookmarksMetrics.finishedAt.set(base.finishedAt)

    if base.applied > 0 {
        BookmarksMetrics.incoming["applied"].add(base.applied)
    }

    if base.failedToApply > 0 {
        BookmarksMetrics.incoming["failed_to_apply"].add(base.failedToApply)
    }

    if base.reconciled > 0 {
        BookmarksMetrics.incoming["reconciled"].add(base.reconciled)
    }

    if base.uploaded > 0 {
        BookmarksMetrics.outgoing["uploaded"].add(base.uploaded)
    }

    if base.failedToUpload > 0 {
        BookmarksMetrics.outgoing["failed_to_upload"].add(base.failedToUpload)
    }

    if base.outgoingBatches > 0 {
        BookmarksMetrics.outgoingBatches.add(base.outgoingBatches)
    }

    if let reason = base.failureReason {
        recordFailureReason(reason: reason,
                            failureReasonMetric: BookmarksMetrics.failureReason)
    }

    if let validation = engineInfo.validation {
        for problemInfo in validation.problems {
            BookmarksMetrics.remoteTreeProblems[problemInfo.name].add(UInt32(clamping: problemInfo.count))
        }
    }
}

private func individualHistorySync(ping: RustSyncTelemetryPing, engineInfo: EngineInfo) throws {
    guard engineInfo.name == SupportedEngines.History.rawValue else {
        let message = "Expected 'history', got \(engineInfo.name)"
        throw TelemetryReportingError.InvalidEngine(message: message)
    }

    let base = BaseGleanSyncPing.fromEngineInfo(uid: ping.uid, info: engineInfo)
    HistoryMetrics.uid.set(base.uid)
    if let deviceId = ping.deviceId {
        HistoryMetrics.hashedDeviceId.set(deviceId)
    }
    HistoryMetrics.startedAt.set(base.startedAt)
    HistoryMetrics.finishedAt.set(base.finishedAt)

    if base.applied > 0 {
        HistoryMetrics.incoming["applied"].add(base.applied)
    }

    if base.failedToApply > 0 {
        HistoryMetrics.incoming["failed_to_apply"].add(base.failedToApply)
    }

    if base.reconciled > 0 {
        HistoryMetrics.incoming["reconciled"].add(base.reconciled)
    }

    if base.uploaded > 0 {
        HistoryMetrics.outgoing["uploaded"].add(base.uploaded)
    }

    if base.failedToUpload > 0 {
        HistoryMetrics.outgoing["failed_to_upload"].add(base.failedToUpload)
    }

    if base.outgoingBatches > 0 {
        HistoryMetrics.outgoingBatches.add(base.outgoingBatches)
    }

    if let reason = base.failureReason {
        recordFailureReason(reason: reason,
                            failureReasonMetric: HistoryMetrics.failureReason)
    }
}

private func individualCreditCardsSync(ping: RustSyncTelemetryPing, engineInfo: EngineInfo) throws {
    guard engineInfo.name == SupportedEngines.CreditCards.rawValue else {
        let message = "Expected 'creditcards', got \(engineInfo.name)"
        throw TelemetryReportingError.InvalidEngine(message: message)
    }

    let base = BaseGleanSyncPing.fromEngineInfo(uid: ping.uid, info: engineInfo)
    CreditcardsMetrics.uid.set(base.uid)
    if let deviceId = ping.deviceId {
        CreditcardsMetrics.hashedDeviceId.set(deviceId)
    }
    CreditcardsMetrics.startedAt.set(base.startedAt)
    CreditcardsMetrics.finishedAt.set(base.finishedAt)

    if base.applied > 0 {
        CreditcardsMetrics.incoming["applied"].add(base.applied)
    }

    if base.failedToApply > 0 {
        CreditcardsMetrics.incoming["failed_to_apply"].add(base.failedToApply)
    }

    if base.reconciled > 0 {
        CreditcardsMetrics.incoming["reconciled"].add(base.reconciled)
    }

    if base.uploaded > 0 {
        CreditcardsMetrics.outgoing["uploaded"].add(base.uploaded)
    }

    if base.failedToUpload > 0 {
        CreditcardsMetrics.outgoing["failed_to_upload"].add(base.failedToUpload)
    }

    if base.outgoingBatches > 0 {
        CreditcardsMetrics.outgoingBatches.add(base.outgoingBatches)
    }

    if let reason = base.failureReason {
        recordFailureReason(reason: reason,
                            failureReasonMetric: CreditcardsMetrics.failureReason)
    }
}

private func individualAddressesSync(ping: RustSyncTelemetryPing, engineInfo: EngineInfo) throws {
    guard engineInfo.name == SupportedEngines.Addresses.rawValue else {
        let message = "Expected 'addresses', got \(engineInfo.name)"
        throw TelemetryReportingError.InvalidEngine(message: message)
    }

    let base = BaseGleanSyncPing.fromEngineInfo(uid: ping.uid, info: engineInfo)
    AddressesMetrics.uid.set(base.uid)
    if let deviceId = ping.deviceId {
        AddressesMetrics.hashedDeviceId.set(deviceId)
    }
    AddressesMetrics.startedAt.set(base.startedAt)
    AddressesMetrics.finishedAt.set(base.finishedAt)

    if base.applied > 0 {
        AddressesMetrics.incoming["applied"].add(base.applied)
    }

    if base.failedToApply > 0 {
        AddressesMetrics.incoming["failed_to_apply"].add(base.failedToApply)
    }

    if base.reconciled > 0 {
        AddressesMetrics.incoming["reconciled"].add(base.reconciled)
    }

    if base.uploaded > 0 {
        AddressesMetrics.outgoing["uploaded"].add(base.uploaded)
    }

    if base.failedToUpload > 0 {
        AddressesMetrics.outgoing["failed_to_upload"].add(base.failedToUpload)
    }

    if base.outgoingBatches > 0 {
        AddressesMetrics.outgoingBatches.add(base.outgoingBatches)
    }

    if let reason = base.failureReason {
        recordFailureReason(reason: reason,
                            failureReasonMetric: AddressesMetrics.failureReason)
    }
}

private func individualTabsSync(ping: RustSyncTelemetryPing, engineInfo: EngineInfo) throws {
    guard engineInfo.name == SupportedEngines.Tabs.rawValue else {
        let message = "Expected 'tabs', got \(engineInfo.name)"
        throw TelemetryReportingError.InvalidEngine(message: message)
    }

    let base = BaseGleanSyncPing.fromEngineInfo(uid: ping.uid, info: engineInfo)
    TabsMetrics.uid.set(base.uid)
    if let deviceId = ping.deviceId {
        TabsMetrics.hashedDeviceId.set(deviceId)
    }
    TabsMetrics.startedAt.set(base.startedAt)
    TabsMetrics.finishedAt.set(base.finishedAt)

    if base.applied > 0 {
        TabsMetrics.incoming["applied"].add(base.applied)
    }

    if base.failedToApply > 0 {
        TabsMetrics.incoming["failed_to_apply"].add(base.failedToApply)
    }

    if base.reconciled > 0 {
        TabsMetrics.incoming["reconciled"].add(base.reconciled)
    }

    if base.uploaded > 0 {
        TabsMetrics.outgoing["uploaded"].add(base.uploaded)
    }

    if base.failedToUpload > 0 {
        TabsMetrics.outgoing["failed_to_upload"].add(base.failedToUpload)
    }

    if base.outgoingBatches > 0 {
        TabsMetrics.outgoingBatches.add(base.outgoingBatches)
    }

    if let reason = base.failureReason {
        recordFailureReason(reason: reason,
                            failureReasonMetric: TabsMetrics.failureReason)
    }
}

private func recordFailureReason(reason: FailureReason,
                                 failureReasonMetric: LabeledMetricType<StringMetricType>)
{
    let metric: StringMetricType? = {
        switch reason.name {
        case .other, .unknown:
            return failureReasonMetric["other"]
        case .unexpected, .http:
            return failureReasonMetric["unexpected"]
        case .auth:
            return failureReasonMetric["auth"]
        case .shutdown:
            return nil
        }
    }()

    let MAX_FAILURE_REASON_LENGTH = 100 // Maximum length for Glean labeled strings
    let message = reason.message ?? "Unexpected error: \(reason.code)"
    metric?.set(String(message.prefix(MAX_FAILURE_REASON_LENGTH)))
}

class BaseGleanSyncPing {
    static let MILLIS_PER_SEC: Int64 = 1000

    var uid: String
    var startedAt: Date
    var finishedAt: Date
    var applied: UInt32
    var failedToApply: UInt32
    var reconciled: UInt32
    var uploaded: UInt32
    var failedToUpload: UInt32
    var outgoingBatches: UInt32
    var failureReason: FailureReason?

    init(uid: String,
         startedAt: Date,
         finishedAt: Date,
         applied: UInt32,
         failedToApply: UInt32,
         reconciled: UInt32,
         uploaded: UInt32,
         failedToUpload: UInt32,
         outgoingBatches: UInt32,
         failureReason: FailureReason? = nil)
    {
        self.uid = uid
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.applied = applied
        self.failedToApply = failedToApply
        self.reconciled = reconciled
        self.uploaded = uploaded
        self.failedToUpload = failedToUpload
        self.outgoingBatches = outgoingBatches
        self.failureReason = failureReason
    }

    static func fromEngineInfo(uid: String, info: EngineInfo) -> BaseGleanSyncPing {
        let failedToApply = (info.incoming?.failed ?? 0) + (info.incoming?.newFailed ?? 0)
        let (uploaded, failedToUpload) = info.outgoing.reduce((0, 0)) { totals, batch in
            let (totalSent, totalFailed) = totals
            return (totalSent + batch.sent, totalFailed + batch.failed)
        }
        let startedAt = TimeInterval(info.at)
        let finishedAt = startedAt + TimeInterval(info.took) / TimeInterval(MILLIS_PER_SEC)
        let ping = BaseGleanSyncPing(uid: uid,
                                     startedAt: Date(timeIntervalSince1970: startedAt),
                                     finishedAt: Date(timeIntervalSince1970: finishedAt),
                                     applied: UInt32(clamping: info.incoming?.applied ?? 0),
                                     failedToApply: UInt32(clamping: failedToApply),
                                     reconciled: UInt32(clamping: info.incoming?.reconciled ?? 0),
                                     uploaded: UInt32(clamping: uploaded),
                                     failedToUpload: UInt32(clamping: failedToUpload),
                                     outgoingBatches: UInt32(info.outgoing.count),
                                     failureReason: info.failureReason)

        return ping
    }
}
