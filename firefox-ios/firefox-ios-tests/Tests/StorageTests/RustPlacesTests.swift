// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import MozillaAppServices
import Shared
import XCTest

@testable import Storage

final class RustPlacesTests: XCTestCase {
    private var files: TemporaryFiles!
    private var places: RustPlaces!

    override func setUp() {
        super.setUp()
        files = makeTemporaryFiles()
        places = RustPlaces(databasePath: files.pathEnsuringRoot(for: "testPlaces.db"))
    }

    override func tearDown() {
        _ = places.forceClose()
        places = nil
        files = nil
        super.tearDown()
    }

    // MARK: - reopenIfClosed

    func testReopenIfClosed_opensDatabase() {
        let opened = expectation(description: "Places opened")

        places.reopenIfClosed { error in
            XCTAssertNil(error)
            opened.fulfill()
        }

        wait(for: [opened], timeout: 5)
        XCTAssertTrue(places.isOpen)
    }

    func testReopenIfClosed_whenAlreadyOpen_completesWithoutError() {
        let opened = expectation(description: "Places opened")
        places.reopenIfClosed { _ in opened.fulfill() }
        wait(for: [opened], timeout: 5)
        XCTAssertTrue(places.isOpen)

        let completed = expectation(description: "Completion called")

        places.reopenIfClosed { error in
            XCTAssertNil(error)
            completed.fulfill()
        }

        wait(for: [completed], timeout: 5)
        XCTAssertTrue(places.isOpen)
    }

    /// A read issued right after the async open, before it finishes, must wait for the open
    /// rather than fail with `connUseAfterApiClosed`.
    func testReadImmediatelyAfterReopenIfClosed_succeeds() {
        let readFinished = expectation(description: "Read finished")

        places.reopenIfClosed()
        places.getMostRecentSearchHistoryMetadata(limit: 10) { result in
            if case .failure(let error) = result {
                XCTFail("Read failed after async open: \(error)")
            }
            readFinished.fulfill()
        }

        wait(for: [readFinished], timeout: 5)
    }

    func testDeferredReadImmediatelyAfterReopenIfClosed_succeeds() {
        places.reopenIfClosed()
        let result = places.getTopFrecentSiteInfos(limit: 10, thresholdOption: .none).value

        XCTAssertTrue(result.isSuccess, "Read failed after async open: \(String(describing: result.failureValue))")
    }

    /// Writes are queued behind the async open on the writer queue.
    func testWriteImmediatelyAfterReopenIfClosed_succeeds() {
        let writeFinished = expectation(description: "Write finished")
        let visit = VisitObservation(url: "https://example.com/", visitType: .link, at: Int64(Date.now()))

        places.reopenIfClosed()
        places.applyObservation(visitObservation: visit) { result in
            if case .failure(let error) = result {
                XCTFail("Write failed after async open: \(error)")
            }
            writeFinished.fulfill()
        }

        wait(for: [writeFinished], timeout: 5)
    }

    /// Reads against a closed database still fail fast rather than hanging.
    func testReadWhileClosed_failsWithConnUseAfterApiClosed() {
        let readFinished = expectation(description: "Read finished")

        places.getMostRecentSearchHistoryMetadata(limit: 10) { result in
            switch result {
            case .success:
                XCTFail("Expected read to fail while Places is closed")
            case .failure(let error):
                XCTAssertTrue(error is PlacesConnectionError, "Unexpected error: \(error)")
            }
            readFinished.fulfill()
        }

        wait(for: [readFinished], timeout: 5)
    }
}
