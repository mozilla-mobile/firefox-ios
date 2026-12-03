// E02a: observe selected app mode separately from MappaMundi's Boolean model.
// App and graph registrations are unchanged. Only the explicitly named stale-model
// case injects a fault. Deferred contract assertions preserve the full replay trace.
@MainActor
final class ModeStateExperimentTests: BaseTestCase {
    private var observations: [[String: Any]] = []
    private var violations: [String] = []

    private var regularSelector: XCUIElement {
        app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)1"]
    }
    private var privateSelector: XCUIElement {
        app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)0"]
    }
    private var tray: XCUIElement { app.otherElements[AccessibilityIdentifiers.TabTray.tabsTray] }

    override func setUp() async throws {
        // Match PrivateBrowsingTest's setup, including session restore.
        launchArguments.append(LaunchArguments.EnableSessionRestore)
        try await super.setUp()
        XCTAssertFalse(iPad(), "E02a controls are defined for the iPhone custom mode selector")
    }

    func testControlRegularPrivateRegular() throws {
        try establishRegularTray()
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        let enteredPrivate = try observe("select-private", requestedPrivate: true, expectedTabs: 0)
        XCTAssertTrue(enteredPrivate, "Positive control must establish private mode")
        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentRegularMode)
        _ = try observe("select-regular", requestedPrivate: false, expectedTabs: 1)
        try finish()
    }

    func testRepeatedPrivateSelection() throws {
        try establishRegularTray()
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        XCTAssertTrue(try observe("select-private", requestedPrivate: true, expectedTabs: 0))
        // Exercise the existing registration directly, without forging model state.
        navigator.performAction(Action.ToggleExperimentPrivateMode)
        _ = try observe("select-private-again", requestedPrivate: true, expectedTabs: 0)
        try finish()
    }

    func testExistingPrivatePanelSequenceWithModeOracle() throws {
        let home = app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        navigator.nowAt(NewTabScreen)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        XCTAssertTrue(try observe("initial-private", requestedPrivate: true, expectedTabs: 0))
        XCTAssertEqual(tray.cells.count, 0, "Original initial tab-count assertion")
        if userState.isPrivate {
            app.buttons[AccessibilityIdentifiers.TabTray.newTabButton].waitAndTap()
            navigator.nowAt(BrowserTab)
        }
        navigator.openURL(path(forTestPage: TestPages.mozillaOrg))
        waitUntilPageLoad()
        waitForTabsButton()
        // Exact action used by testPrivateBrowserPanelView to 'go to regular browser'.
        navigator.toggleOff(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        _ = try observe("existing-toggle-off-private-selector", requestedPrivate: false, expectedTabs: 1)
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        _ = try observe("existing-toggle-on-private-selector", requestedPrivate: true, expectedTabs: 1)
        navigator.nowAt(TabTray)
        XCTAssertEqual(tray.cells.count, 1, "Original final tab-count assertion")
        try finish()
    }

    func testInjectedStaleModelSkipsModeSetup() throws {
        try establishRegularTray()
        // Deliberate negative control: this does not establish a natural stale-state frequency.
        userState.isPrivate = true
        navigator.synchronizeWithUserState()
        navigator.toggleOn(userState.isPrivate, withAction: Action.ToggleExperimentPrivateMode)
        _ = try observe("injected-private-model-then-toggle-on", requestedPrivate: true, expectedTabs: 0)
        try finish()
    }

    private func establishRegularTray() throws {
        XCTAssertTrue(app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
            .waitForExistence(timeout: 10))
        navigator.nowAt(NewTabScreen)
        navigator.goto(TabTray)
        // Initial tray creation exposes neither selector as selected on this build.
        // Establish regular mode with a real direct tap before validating the oracle.
        // This does not invoke the graph's inversion recorder or alter its Boolean.
        XCTAssertTrue(regularSelector.waitForExistence(timeout: 10))
        regularSelector.tap()
        XCTAssertTrue(try observe("baseline-regular", requestedPrivate: false, expectedTabs: 1),
                      "Precondition: actual regular tray and model must agree")
    }

    private func sample() -> [String: Any] {
        let regularExists = regularSelector.exists
        let privateExists = privateSelector.exists
        let trayExists = tray.exists
        return [
            "regularExists": regularExists,
            "privateExists": privateExists,
            "regularSelected": regularExists && regularSelector.isSelected,
            "privateSelected": privateExists && privateSelector.isSelected,
            "trayExists": trayExists,
            "tabCount": trayExists ? tray.cells.count : -1,
            "privateEmptyLearnMoreExists": app.buttons[AccessibilityIdentifiers.TabTray.learnMoreButton].exists,
            "modelIsPrivate": userState.isPrivate,
            "graphState": navigator.screenState
        ]
    }

    private func matches(_ state: [String: Any], requestedPrivate: Bool, expectedTabs: Int) -> Bool {
        state["trayExists"] as? Bool == true &&
        state["privateSelected"] as? Bool == requestedPrivate &&
        state["regularSelected"] as? Bool == !requestedPrivate &&
        state["tabCount"] as? Int == expectedTabs
    }

    @discardableResult
    private func observe(_ step: String, requestedPrivate: Bool, expectedTabs: Int) throws -> Bool {
        let atReturn = sample()
        let start = ProcessInfo.processInfo.systemUptime
        // One predicate requires the signals together; it is still sequential AX sampling,
        // not an atomic snapshot or proof of the browser's underlying privacy guarantees.
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in
            matches(sample(), requestedPrivate: requestedPrivate, expectedTabs: expectedTabs)
        }, object: nil)
        let result = XCTWaiter.wait(for: [expectation], timeout: 5)
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        let afterWait = sample()
        let appMatches = result == .completed && matches(afterWait, requestedPrivate: requestedPrivate,
                                                        expectedTabs: expectedTabs)
        let modelMatches = userState.isPrivate == requestedPrivate
        let contractHolds = appMatches && modelMatches
        let evidence: [String: Any] = [
            "step": step, "requestedPrivate": requestedPrivate, "expectedTabs": expectedTabs,
            "atReturn": atReturn, "afterWait": afterWait, "waitCompleted": result == .completed,
            "observationElapsedMs": elapsed, "appMatchesRequest": appMatches,
            "modelMatchesRequest": modelMatches, "contractHolds": contractHolds
        ]
        observations.append(evidence)
        if !contractHolds { violations.append(step) }
        try attachJSON(evidence, named: "E02a-\(step).json")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E02a-\(step)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        return contractHolds
    }

    private func finish() throws {
        try attachJSON([
            "experiment": "E02a-mode-state-v2", "test": name,
            "injectedModelFault": name.contains("InjectedStaleModel"),
            "observations": observations, "violations": violations,
            "os": ProcessInfo.processInfo.operatingSystemVersionString
        ], named: "E02a-evidence.json")
        XCTAssertTrue(violations.isEmpty, "MODE_CONTRACT_VIOLATION: \(violations.joined(separator: ", "))")
    }

    private func attachJSON(_ object: [String: Any], named name: String) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        print("E02A_EVIDENCE " + String(decoding: data, as: UTF8.self))
    }
}
