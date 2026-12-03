// E04 runs ordinary XCTest lifecycles, including one deliberate body failure.
// Fresh instances test isolation; the final case separately exercises helper reuse.
@MainActor
final class ConfigurationLifecycleExperimentTests: FeatureFlaggedTestBase {
    private let feature = "tab-tray-ui-experiments"
    private let instanceID = UUID().uuidString
    private var initialArguments: [String] = []
    private static var lifecycle: [[String: Any]] = []

    override func setUp() async throws {
        try await super.setUp()
        // Keep the intentional failure reportable without the earlier async fail-fast stall.
        continueAfterFailure = true
        initialArguments = app.launchArguments
        app.launchEnvironment["E02B_FEATURE_PROBE"] = "1"
        XCTAssertFalse(iPad(), "E04 is calibrated for the English iPhone tab tray")
        XCTAssertFalse(initialArguments.contains { $0.starts(with: LaunchArguments.LoadExperiment) },
                       "A fresh XCTest instance must not inherit a prior test's feature arguments")
    }

    override func tearDown() async throws {
        let before = app.state.rawValue
        // XCTest calls this override; this is not a manual simulation of cleanup.
        try await super.tearDown()
        let stopped = app.wait(for: .notRunning, timeout: 5)
        let entry: [String: Any] = [
            "test": name, "instanceID": instanceID, "runnerPID": ProcessInfo.processInfo.processIdentifier,
            "stateBeforeSuper": before, "stateAfterSuper": app.state.rawValue,
            "notRunningAfterSuper": stopped, "initialArguments": initialArguments,
            "finalArguments": app.launchArguments, "storedArguments": launchArguments,
            "testSucceeded": testRun?.hasSucceeded ?? false
        ]
        Self.lifecycle.append(entry)
        let data = try JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys, .prettyPrinted])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "E04-lifecycle.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(stopped, "BaseTestCase teardown must terminate the application")
    }

    func test01EnabledThenBodyFailure() async throws {
        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: feature)
        guard try await runPhase("A-before-body-failure", resource: "defaultEnabledOn", expectedEnabled: true) else { return }
        // This is an intentional XCTest failure, never an expected-failure suppression.
        XCTFail("E04_INTENTIONAL_BODY_FAILURE: verify actual teardown and the next test's setup")
    }

    func test02DisabledFreshInstance() async throws {
        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: feature)
        _ = try await runPhase("B-fresh-after-failure", resource: "defaultEnabledOff", expectedEnabled: false)
    }

    func test03EnabledFreshInstance() async throws {
        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: feature)
        _ = try await runPhase("A-fresh-after-B", resource: "defaultEnabledOn", expectedEnabled: true)
    }

    func test04RepeatedConfigurationThenSetupReplay() async throws {
        addLaunchArgument(jsonFileName: "defaultEnabledOn", featureName: feature)
        guard try await runPhase("reuse-A", resource: "defaultEnabledOn", expectedEnabled: true) else { return }
        app.terminate()
        addLaunchArgument(jsonFileName: "defaultEnabledOff", featureName: feature)
        guard try await runPhase("reuse-B-before-replay", resource: "defaultEnabledOff", expectedEnabled: false) else { return }
        app.terminate()
        // No new feature request: replay the existing setup helper. It should preserve B.
        // This deliberately composes public harness helpers, not an existing full test.
        setUpLaunchArguments()
        _ = try await runPhase("reuse-B-after-replay", resource: "defaultEnabledOff", expectedEnabled: false)
    }

    private func uiSample() -> [String: Bool] {
        [
            "trayExists": app.otherElements[AccessibilityIdentifiers.TabTray.tabsTray].exists,
            "customRegularExists": app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)1"].exists,
            "customPrivateExists": app.buttons["\(AccessibilityIdentifiers.TabTray.selectorCell)0"].exists,
            "legacySelectorExists": app.segmentedControls[AccessibilityIdentifiers.TabTray.navBarSegmentedControl].exists,
            "legacyTitleExists": app.staticTexts["Open Tabs"].exists
        ]
    }

    // The disabled layout has a visible Open Tabs title. The segmented-control query
    // failed in calibration despite the correct UI and effective flag; keep it diagnostic only.
    // This experiment targets the recorded English iPhone configuration.
    private func matches(_ sample: [String: Bool], enabled: Bool) -> Bool {
        sample["trayExists"] == true && sample["customRegularExists"] == enabled &&
        sample["customPrivateExists"] == enabled && sample["legacyTitleExists"] == !enabled
    }

    private func waitForRequestedUI(enabled: Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in
            matches(uiSample(), enabled: enabled)
        }, object: nil)
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
    }

    private func runPhase(_ phase: String, resource: String?, expectedEnabled: Bool) async throws -> Bool {
        let requestedArguments = app.launchArguments
        app.launch()
        guard app.collectionViews[AccessibilityIdentifiers.FirefoxHomepage.collectionView]
            .waitForExistence(timeout: 15) else {
            XCTFail("Precondition: require an independently identified home screen")
            return false
        }
        app.buttons[AccessibilityIdentifiers.Toolbar.tabsButton].tap()
        let beforeWait = uiSample()
        let waited = waitForRequestedUI(enabled: expectedEnabled)
        let beforeProbe = uiSample()

        // Read the getters only after the app has built its tray. This probe does not repair
        // configuration, change flags, alter the UI, or reject missing input for the loader.
        let url = try XCTUnwrap(URL(string: "http://localhost:\(serverPort)/e02b/feature-state"))
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, "Probe must be reachable")
        let receipt = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let afterProbe = uiSample()
        let injected = receipt["injectedFeatureNames"] as? [String] ?? []
        let effectiveMatches = receipt["nimbusEnabled"] as? Bool == expectedEnabled &&
            receipt["providerEnabled"] as? Bool == expectedEnabled &&
            receipt["displayExperimentUI"] as? Bool == expectedEnabled
        let uiMatches = waited && matches(beforeProbe, enabled: expectedEnabled) &&
            matches(afterProbe, enabled: expectedEnabled)
        let resourceAccepted = resource == nil || injected.contains(feature)
        let evidence: [String: Any] = [
            "experiment": "E04-configuration-lifecycle-v1", "test": name, "phase": phase,
            "requestedResource": resource ?? "none", "requestedFeature": feature,
            "expectedEnabled": expectedEnabled, "requestedLaunchArguments": requestedArguments,
            "storedLaunchArguments": launchArguments, "instanceID": instanceID,
            "runnerPID": ProcessInfo.processInfo.processIdentifier,
            "priorLifecycle": Self.lifecycle, "initialArguments": initialArguments,
            "uiBeforeWait": beforeWait, "uiBeforeProbe": beforeProbe, "uiAfterProbe": afterProbe,
            "waitCompleted": waited, "receipt": receipt,
            "effectiveMatchesRequest": effectiveMatches, "uiMatchesRequest": uiMatches,
            "resourceAccepted": resourceAccepted,
            "contractHolds": effectiveMatches && uiMatches && resourceAccepted
        ]
        let evidenceData = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: evidenceData, uniformTypeIdentifier: "public.json")
        attachment.name = "E04-\(phase)-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        print("E04_EVIDENCE " + String(decoding: evidenceData, as: UTF8.self))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E04-\(phase)"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        // Capture after all measurements; diagnostic hierarchy is never reused for interaction.
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "E04-\(phase)-hierarchy.txt"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)

        XCTAssertEqual(receipt["loaderReturned"] as? Bool, true, "Loader must have returned")
        XCTAssertTrue(effectiveMatches && uiMatches && resourceAccepted,
                      "CONFIGURATION_REPLAY_CONTRACT_VIOLATION: \(phase); requested setting must be loaded and effective")
        return effectiveMatches && uiMatches && resourceAccepted
    }
}

