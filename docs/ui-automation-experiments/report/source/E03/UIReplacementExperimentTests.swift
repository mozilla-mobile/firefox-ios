// E03 distinguishes a retained query handle from a captured observation and fixed coordinates.
// All injected changes use the real menu reload path. They are not natural-flake measurements.
@MainActor
final class UIReplacementExperimentTests: FeatureFlaggedTestBase {
    private var boundaries: [[String: Any]] = []

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = true
        app.launchEnvironment["E03_MENU_PROBE"] = name.contains("Uninstrumented") ? "0" : "1"
    }

    func testUninstrumentedNamedControl() async throws { try await exercise("uninstrumented", instrumented: false) }
    func testNaturalNamedControl() async throws { try await exercise("natural") }
    func testMappaNamedLocatorAfterReplacement() async throws { try await exercise("named-replacement") }
    func testCapturedCoordinateAfterReplacement() async throws { try await exercise("captured-coordinate") }
    func testWaitAndTapDuringReloadBurst() async throws { try await exercise("burst") }

    private func mark(_ name: String) {
        boundaries.append(["name": name, "testUptime": ProcessInfo.processInfo.systemUptime])
    }

    private func request(_ resource: String, command: Bool = false) async throws -> [String: Any] {
        let url = try XCTUnwrap(URL(string: "http://localhost:\(serverPort)/e03/\(resource)"))
        var request = URLRequest(url: url)
        request.httpMethod = command ? "POST" : "GET"
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let start = ProcessInfo.processInfo.systemUptime
        let (data, response) = try await URLSession.shared.data(for: request)
        let end = ProcessInfo.processInfo.systemUptime
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let receipt = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        boundaries.append(["name": "request:\(resource)", "testSend": start, "testReceive": end,
                           "appUptime": receipt["appUptime"] ?? -1])
        if command { XCTAssertEqual(receipt["accepted"] as? Bool, true, "Injection/marker must be accepted") }
        return receipt
    }

    private func waitForEither(_ bookmarks: XCUIElement, _ history: XCUIElement) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            bookmarks.exists || history.exists
        }, object: nil)], timeout: 5) == .completed
    }

    private func exercise(_ mode: String, instrumented: Bool = true) async throws {
        app.launch()
        guard app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
            .waitForExistence(timeout: 15) else { XCTFail("Require home before menu experiment"); return }
        // The graph creates its named element handles before this menu is presented.
        navigator.nowAt(NewTabScreen)
        navigator.goto(BrowserTabMenu)
        let named = app.tables.cells.buttons[AccessibilityIdentifiers.MainMenu.bookmarks]
        guard named.waitForExistence(timeout: 10), named.isHittable else {
            XCTFail("Require an actionable Bookmarks control before the challenge"); return
        }
        if instrumented { _ = try await request("before-observation", command: true) }
        mark("snapshot.begin")
        let captured = try named.snapshot()
        let initialValue = captured.value as? String ?? ""
        let initialIdentifier = captured.identifier
        let frame = captured.frame
        mark("snapshot.returned")
        if instrumented { _ = try await request("after-observation", command: true) }
        XCTAssertEqual(initialIdentifier, AccessibilityIdentifiers.MainMenu.bookmarks)
        if instrumented {
            guard initialValue.hasPrefix("E03:") else { XCTFail("Require generation tag in snapshot"); return }
        }
        if mode == "named-replacement" || mode == "captured-coordinate" {
            _ = try await request("swap", command: true)
        }
        if instrumented { _ = try await request("before-action", command: true) }
        if mode == "burst" { _ = try await request("burst", command: true) }
        mark("action.begin")
        if mode == "named-replacement" {
            navigator.goto(LibraryPanel_Bookmarks)
        } else if mode == "captured-coordinate" {
            // This deliberately freezes screen coordinates from the old snapshot. It is not
            // equivalent to an element-relative XCUICoordinate that can re-resolve its reference.
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        } else {
            named.waitAndTap()
        }
        mark("action.returned")
        if instrumented { _ = try await request("after-action", command: true) }
        let bookmarks = app.tables["Bookmarks List"]
        let history = app.tables[AccessibilityIdentifiers.LibraryPanels.HistoryPanel.tableView]
        let arrived = waitForEither(bookmarks, history)
        let observedBookmarks = bookmarks.exists
        let observedHistory = history.exists
        let receipt = instrumented ? try await request("state") : [:]
        let events = receipt["events"] as? [[String: Any]] ?? []
        let taps = events.filter { $0["kind"] as? String == "tap-handler" }
        let correctRecipient = !instrumented || (taps.count == 1 &&
            taps.first?["identifier"] as? String == AccessibilityIdentifiers.MainMenu.bookmarks)
        let evidence: [String: Any] = [
            "experiment": "E03-v1", "test": name, "mode": mode, "instrumented": instrumented,
            "capturedIdentifier": initialIdentifier, "capturedValue": initialValue,
            "capturedValueAfterAction": captured.value as? String ?? "",
            "capturedFrame": [frame.origin.x, frame.origin.y, frame.width, frame.height],
            "boundaries": boundaries, "receipt": receipt,
            "navigatorScreen": navigator.screenState,
            "arrivalWaitCompleted": arrived, "bookmarksVisible": observedBookmarks,
            "historyVisible": observedHistory, "correctRecipient": correctRecipient,
            "contractHolds": arrived && observedBookmarks && !observedHistory && correctRecipient
        ]
        let data = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "E03-\(mode)-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E03-\(mode)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        print("E03_RESULT \(mode) bookmarks=\(observedBookmarks) history=\(observedHistory) correctRecipient=\(correctRecipient)")
        if instrumented { XCTAssertEqual(receipt["dropped"] as? Int, 0, "Journal must not truncate") }
        XCTAssertTrue(arrived && observedBookmarks && !observedHistory && correctRecipient,
                      "OBSERVATION_ACTION_CONTRACT_VIOLATION: \(mode); require Bookmarks recipient and destination")
    }
}
