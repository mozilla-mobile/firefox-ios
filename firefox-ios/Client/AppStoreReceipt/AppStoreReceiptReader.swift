// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation

protocol AppStoreReceiptReading: Sendable {
    var receiptExists: Bool { get }
    func originalAppVersion() async throws -> String?
}

struct AppStoreReceiptReader: AppStoreReceiptReading {
    private let receiptURL: URL?
    private let parser = AppStoreReceiptParser()

    init(receiptURL: URL? = Bundle.main.appStoreReceiptURL) {
        self.receiptURL = receiptURL
    }

    var receiptExists: Bool {
        guard let receiptURL else { return false }
        return FileManager.default.fileExists(atPath: receiptURL.path)
    }

    func originalAppVersion() async throws -> String? {
        guard let receiptURL else { return nil }
        do {
            let data = try Data(contentsOf: receiptURL)
            return parser.originalAppVersion(in: data)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }
}
