// E05 records natural state/UI activity. No reload injection, action retry or settling sleep.
@MainActor
final class NaturalHomepageUpdateExperimentTests: FeatureFlaggedTestBase {
    private var boundaries: [[String: Any]] = []
    private var cycles: [[String: Any]] = []
    private var instrumented: Bool { !name.contains("ProbeDisabled") }

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = true
        app.launchEnvironment["E05_HOME_PROBE"] = instrumented ? "1" : "0"
    }

    func test01ProbeDisabledControl() async throws { try await exercise() }
    func test02NaturalHomepageA() async throws { try await exercise() }
    func test03NaturalHomepageB() async throws { try await exercise() }
    func test04NaturalHomepageC() async throws { try await exercise() }

    private func mark(_ name: String, cycle: Int) {
        boundaries.append(["name": name, "cycle": cycle, "testUptime": ProcessInfo.processInfo.systemUptime])
    }

    private func request(_ resource: String, cycle: Int) async throws -> [String: Any] {
        let url = try XCTUnwrap(URL(string: "http://localhost:\(serverPort)/e05/\(resource)"))
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let send = ProcessInfo.processInfo.systemUptime
        let (data, response) = try await URLSession.shared.data(for: request)
        let receive = ProcessInfo.processInfo.systemUptime
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let receipt = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        boundaries.append(["name": resource, "cycle": cycle, "testSend": send, "testReceive": receive,
                           "appUptime": receipt["appUptime"] ?? -1])
        return receipt
    }

    private func save(_ receipt: [String: Any]) throws {
        let evidence: [String: Any] = [
            "experiment": "E05-v1", "test": name, "instrumented": instrumented,
            "cycles": cycles, "boundaries": boundaries, "receipt": receipt,
            "launchArguments": app.launchArguments,
            "contractHolds": cycles.count == 3 && cycles.allSatisfy { $0["contractHolds"] as? Bool == true }
        ]
        let data = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "E05-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E05-final-home"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func exercise() async throws {
        // This is the same semantic address-field selector used by BrowserScreen.addressBar.
        let address = app.textFields[AccessibilityIdentifiers.Browser.AddressToolbar.searchTextField]
        let cancel = app.buttons[AccessibilityIdentifiers.Browser.UrlBar.cancelButton]
        let home = app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
        app.launch()
        guard home.waitForExistence(timeout: 15), address.waitForExistence(timeout: 10) else {
            if instrumented { try save(try await request("state", cycle: 0)) }
            XCTFail("E05_PRECONDITION: require homepage and address field")
            return
        }
        for cycle in 1...3 {
            if instrumented { _ = try await request("before-observation", cycle: cycle) }
            mark("observation.begin", cycle: cycle)
            let exists = address.exists
            let hittable = address.isHittable
            let frame = address.frame
            mark("observation.returned", cycle: cycle)
            if instrumented { _ = try await request("after-observation", cycle: cycle) }
            guard exists && hittable else {
                if instrumented { try save(try await request("state", cycle: cycle)) }
                XCTFail("E05_PRECONDITION: address field must be actionable")
                return
            }
            mark("action.begin", cycle: cycle)
            address.waitAndTap()
            mark("action.returned", cycle: cycle)
            if instrumented { _ = try await request("after-action", cycle: cycle) }
            let editArrived = cancel.waitForExistence(timeout: 5) && app.keyboards.firstMatch.exists
            let fieldPresent = address.exists
            if editArrived { cancel.waitAndTap() }
            let cancelGone = cancel.waitForNonExistence(timeout: 5)
            let homeReturned = home.waitForExistence(timeout: 5) && address.exists
            if instrumented { _ = try await request("after-cancel", cycle: cycle) }
            let valid = editArrived && fieldPresent && cancelGone && homeReturned
            cycles.append(["cycle": cycle, "existsBefore": exists, "hittableBefore": hittable,
                           "frameBefore": [frame.origin.x, frame.origin.y, frame.width, frame.height],
                           "editArrived": editArrived, "fieldPresent": fieldPresent,
                           "cancelGone": cancelGone, "homeReturned": homeReturned, "contractHolds": valid])
            if !valid { break }
        }
        let receipt = instrumented ? try await request("state", cycle: 4) : [:]
        try save(receipt)
        if instrumented { XCTAssertEqual(receipt["dropped"] as? Int, 0, "E05 journal must not truncate") }
        XCTAssertTrue(cycles.count == 3 && cycles.allSatisfy { $0["contractHolds"] as? Bool == true },
                      "E05_ACTION_OUTCOME_VIOLATION: require edit mode then return home on each first attempt")
    }
}
