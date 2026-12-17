// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Common

import class MozillaAppServices.SyncManagerComponent
import enum MozillaAppServices.SyncManagerError
import struct MozillaAppServices.SyncParams
import struct MozillaAppServices.SyncResult

public final class RustSyncManagerAPI: Sendable {
    private let logger: Logger
    private let dispatchQueue: DispatchQueueInterface
    let api: SyncManagerComponent

    // Names of collections that can be enabled/disabled locally.
    public enum TogglableEngine: String, CaseIterable, Sendable {
        case tabs
        case passwords
        case bookmarks
        case history
        case creditcards
        case addresses
    }

    public let rustTogglableEngines: [TogglableEngine] = [.tabs, .passwords, .bookmarks, .history, .creditcards, .addresses]
    public init(logger: Logger = DefaultLogger.shared, dispatchQueue: DispatchQueueInterface = DispatchQueue.global()) {
        self.api = SyncManagerComponent()
        self.logger = logger
        self.dispatchQueue = dispatchQueue
    }

    public func disconnect() {
        dispatchQueue.async { [unowned self] in
            self.api.disconnect()
        }
    }

    public func sync(params: SyncParams,
                     completion: @escaping @Sendable (SyncResult) -> Void) {
        dispatchQueue.async { [weak self] in
            do {
                guard let result = try self?.api.sync(params: params) else { return }

                completion(result)
            } catch let err as NSError {
                if let syncError = err as? SyncManagerError {
                    let syncErrDescription = syncError.localizedDescription
                    self?.logger.log("Rust SyncManager sync error: \(syncErrDescription)",
                                     level: .warning,
                                     category: .sync)
                } else {
                    let errDescription = err.localizedDescription
                    self?.logger.log("""
                        Unknown error when attempting a rust SyncManager sync:
                        \(errDescription)
                        """,
                        level: .warning,
                        category: .sync)
                }
            }
        }
    }

    public func reportSyncTelemetry(syncResult: SyncResult,
                                    completion: @escaping @Sendable (String) -> Void) {
        DispatchQueue.global().async { [unowned self] in
            do {
                try SyncManagerComponent.reportSyncTelemetry(syncResult: syncResult)
            } catch let err as NSError {
                let description = err.localizedDescription
                self.logger.log("""
                    Unknown error when reporting telemetry for the Rust SyncManager:
                    \(description)
                    """,
                    level: .warning,
                    category: .sync)
                completion(description)
            }
        }
    }

    public func reportOpenSyncSettingsMenuTelemetry() {
        DispatchQueue.global().async {
            SyncManagerComponent.reportOpenSyncSettingsMenuTelemetry()
        }
    }

    public func reportSaveSyncSettingsTelemetry(enabledEngines: [String], disabledEngines: [String]) {
        DispatchQueue.global().async {
            SyncManagerComponent.reportSaveSyncSettingsTelemetry(enabledEngines: enabledEngines,
                                                                 disabledEngines: disabledEngines)
        }
    }

    public func reportEngineToggledSyncSettingsTelemetry(engine: String,
                                                         enabled: Bool,
                                                         enabledCount: Int32?) {
        DispatchQueue.global().async {
            SyncManagerComponent.reportEngineToggledSyncSettingsTelemetry(engine: engine,
                                                                          enabled: enabled,
                                                                          enabledCount: enabledCount)
        }
    }

    public func getAvailableEngines(completion: @escaping @Sendable ([String]) -> Void) {
        DispatchQueue.global().async { [unowned self] in
            let engines = self.api.getAvailableEngines()
            completion(engines)
        }
    }
}
