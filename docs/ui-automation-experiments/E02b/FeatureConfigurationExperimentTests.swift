// E02b uses the real launch-argument helper and loader, with an opt-in read-only
// app probe. A missing filename is the only injected fault; no flag is forced by the probe.
@MainActor
final class FeatureConfigurationExperimentTests: FeatureFlaggedTestBase {
    private let feature = "tab-tray-ui-experiments"
    private let missingFile = "E02b_missing_defaultEnabledOff"
    private var baselineArguments: [String] = []

    override func setUp() async throws {
        try await super.setUp()
        // A fail-fast assertion in this async experiment stalled the initial runner at teardown.
        // Record failures normally; explicit guards stop invalid preconditions from continuing.
        continueAfterFailure = true
        XCTAssertFalse(iPad(), "E02b controls target the iPhone tab-tray layouts")
        baselineArguments = app.launchArguments
        app.launchEnvironment["E02B_FEATURE_PROBE"] = "1"
    }

    func testValidEnabledResource() async throws {
        _ = try await runPhase("valid-enabled", resource: "defaultEnabledOn", expectedEnabled: true)
    }

    func testValidDisabledResource() async throws {
        _ = try await runPhase("valid-disabled", resource: "defaultEnabledOff", expectedEnabled: false)
    }

    func testMissingDisabledResourceAfterEnabledBaseline() async throws {
        // Check the opposite baseline in this same case; never infer it from another test's order.
        guard try await runPhase("baseline-no-override", resource: nil, expectedEnabled: true) else { return }
        app.terminate()
        _ = try await runPhase("missing-disabled", resource: missingFile, expectedEnabled: false)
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
        // Give every launch one request. This avoids confounding the missing-file experiment
        // with the helper's separate repeated-argument accumulation behavior.
        app.launchArguments = baselineArguments
        launchArguments = baselineArguments
        if let resource { addLaunchArgument(jsonFileName: resource, featureName: feature) }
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
            "experiment": "E02b-feature-configuration-v3", "test": name, "phase": phase,
            "requestedResource": resource ?? "none", "requestedFeature": feature,
            "expectedEnabled": expectedEnabled, "requestedLaunchArguments": requestedArguments,
            "uiBeforeWait": beforeWait, "uiBeforeProbe": beforeProbe, "uiAfterProbe": afterProbe,
            "waitCompleted": waited, "receipt": receipt,
            "effectiveMatchesRequest": effectiveMatches, "uiMatchesRequest": uiMatches,
            "resourceAccepted": resourceAccepted,
            "contractHolds": effectiveMatches && uiMatches && resourceAccepted
        ]
        let evidenceData = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: evidenceData, uniformTypeIdentifier: "public.json")
        attachment.name = "E02b-\(phase)-evidence.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        print("E02B_EVIDENCE " + String(decoding: evidenceData, as: UTF8.self))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "E02b-\(phase)"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        // Capture after all measurements; diagnostic hierarchy is never reused for interaction.
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "E02b-\(phase)-hierarchy.txt"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)

        XCTAssertEqual(receipt["loaderReturned"] as? Bool, true, "Loader must have returned")
        XCTAssertTrue(effectiveMatches && uiMatches && resourceAccepted,
                      "FEATURE_CONFIGURATION_CONTRACT_VIOLATION: \(phase); requested setting must be loaded and effective")
        return effectiveMatches && uiMatches && resourceAccepted
    }
}
