// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import MozillaAppServices
import Storage
import WebDataTransfer

struct PlacesHistoryImportStorage: BrowserDataHistoryImportStorage {
    private let places: RustPlaces

    init(places: RustPlaces) {
        self.places = places
    }

    func addVisit(_ visit: BrowserTransferHistoryVisit) async throws {
        let observation = VisitObservation(
            url: visit.url.absoluteString,
            title: visit.title,
            visitType: .link,
            at: visit.millisecondsSince1970
        )
        _ = places.reopenIfClosed()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            places.withWriter({ connection in
                try connection.applyObservation(visitObservation: observation)
            }, completion: { result in
                continuation.resume(with: result)
            })
        }
    }
}
