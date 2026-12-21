// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import VPNKit
@testable import Client

final class MockVPNGuardian: VPNGuardianProviding, @unchecked Sendable {
    var passResult: Result<VPNProxyPass, Error> = .success(
        VPNProxyPass(
            bearerToken: "initial-token",
            notBefore: Date(),
            expiresAt: Date().addingTimeInterval(3600),
            usage: VPNProxyUsage(max: 1_000, remaining: 1_000, reset: .distantFuture, unlimited: false)
        )
    )
    var usageResult: Result<VPNProxyUsage, Error> = .success(
        VPNProxyUsage(max: 0, remaining: 0, reset: Date(), unlimited: false)
    )
    /// Delays `getPass` without honouring cancellation, like a slow App Attest request.
    var passDelay: TimeInterval = 0
    var passRotationInitialPasses: [VPNProxyPass] = []
    var onPassRotation: (() -> Void)?
    /// Returned by the first `passRotation` call.
    let rotation = AsyncThrowingStream<VPNProxyPass, Error>.makeStream()
    /// A fresh stream per later call, since cancelling a rotation (e.g. on pause) finishes its stream.
    private(set) var laterRotations: [AsyncThrowingStream<VPNProxyPass, Error>.Continuation] = []

    func getPass() async throws -> VPNProxyPass {
        let delay = passDelay
        if delay > 0 {
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + delay) { continuation.resume() }
            }
        }
        return try passResult.get()
    }

    func getUsage() async throws -> VPNProxyUsage {
        return try usageResult.get()
    }

    func passRotation(after initial: VPNProxyPass) -> AsyncThrowingStream<VPNProxyPass, Error> {
        passRotationInitialPasses.append(initial)
        onPassRotation?()
        guard passRotationInitialPasses.count > 1 else { return rotation.stream }
        let later = AsyncThrowingStream<VPNProxyPass, Error>.makeStream()
        laterRotations.append(later.continuation)
        return later.stream
    }
}
