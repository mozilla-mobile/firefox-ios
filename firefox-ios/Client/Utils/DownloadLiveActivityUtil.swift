// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/
import Foundation
import WidgetKit

typealias DownloadState = DownloadLiveActivityAttributes.ContentState.Download

// TODO: FXIOS-11619 investigate ways to move DownloadLiveActivityUtil code into DownloadLiveActivityAttributes
enum DownloadLiveActivityUtil {
    static func generateDownloadStateFromDownload(download: Download) -> DownloadState {
        return DownloadState(
            fileName: download.filename,
            hasContentEncoding: download.hasContentEncoding,
            totalBytesExpected: download.totalBytesExpected,
            bytesDownloaded: download.bytesDownloaded,
            isComplete: download.isComplete)
    }

    static func buildContentState(downloads: [Download]) -> [DownloadState] {
        return downloads.map({ download in generateDownloadStateFromDownload(download: download) })
    }
}
