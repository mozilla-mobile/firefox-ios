// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean

struct SyncUpdateBannerTelemetry {
    private let gleanWrapper: GleanWrapper

    init(gleanWrapper: GleanWrapper = DefaultGleanWrapper()) {
        self.gleanWrapper = gleanWrapper
    }

    func recordShown() {
        gleanWrapper.recordEvent(for: GleanMetrics.SyncSettings.cwtsUpgradeNoticeShown)
    }

    func recordLinkClicked() {
        gleanWrapper.recordEvent(for: GleanMetrics.SyncSettings.cwtsUpgradeNoticeLinkClicked)
    }

    func recordDismissed() {
        gleanWrapper.recordEvent(for: GleanMetrics.SyncSettings.cwtsUpgradeNoticeDismissed)
    }
}
