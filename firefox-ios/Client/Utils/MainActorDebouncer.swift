// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

@MainActor
final class MainActorDebouncer {
    /// The delay, with negative and NaN intervals clamped to zero.
    let delay: Duration
    private var task: Task<Void, Never>?

    init(delay: TimeInterval) {
        self.delay = .seconds(max(0, delay))
    }

    func call(action: @escaping @MainActor () -> Void) {
        task?.cancel()

        task = Task { [delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            action()
        }
    }

    func cancel() {
        task?.cancel()
    }
}
