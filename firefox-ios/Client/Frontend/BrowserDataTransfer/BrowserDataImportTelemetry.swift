// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Glean

/// Records browser data import telemetry. Never records URLs, titles, browser names, or tokens.
struct BrowserDataImportTelemetry: Sendable {
    private let gleanWrapper: GleanWrapper

    init(gleanWrapper: GleanWrapper = DefaultGleanWrapper()) {
        self.gleanWrapper = gleanWrapper
    }

    /// Recorded once per tap on the visible, enabled Data Management import action.
    func importButtonTapped() {
        gleanWrapper.recordEvent(for: GleanMetrics.BrowserDataTransfer.importButtonTapped)
    }

    /// Recorded once when an import's BrowserKit data stream ends normally, independently of Firefox saving it.
    func importSucceeded() {
        gleanWrapper.recordEvent(for: GleanMetrics.BrowserDataTransfer.importSuccessful)
    }
}
