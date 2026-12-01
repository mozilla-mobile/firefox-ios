# XCTest and XCUIAutomation synchronization and oracle audit

XCTest supplies query resolution, event synthesis, automatic waiting, expectations and measurements. None of those primitives, by itself, establishes that Firefox completed the intended state transition, that observations belong to one document generation, or that an action produced its promised outcome. A green result establishes the assertions actually enforced by the test. It does not strengthen their meaning.

The Firefox iOS audit therefore includes Apple's APIs as part of the dependency chain. The key distinction is between a documented primitive behaving as designed but being overinterpreted, an implementation-dependent behavior, and a demonstrated framework defect. The findings here mostly concern the first two. They do not establish that XCTest's implementation is generally broken.

The installed toolchain is **Xcode 27.1, build 27A9275**. Source references use the same Firefox iOS and MappaMundi revisions as the [main audit](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/mappamundi-fenix-technical-audit.md). SDK headers, public documentation, historical Apple architecture slides and the existing iOS test activity trace establish different levels of evidence. Three small experiments were also run against this installation's **macOS XCTest**, without launching Firefox or a simulator. They verify expectation semantics; they do not measure the iOS accessibility server, UI query freshness, or gesture scheduling. Apple's closed-source cache invalidation and quiescence algorithms are not reconstructed here.

## Observed behavior in the installed XCTest

The [runnable probe source](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/XCTestContractProbe.swift) and [execution log](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/xctest-contract-probe.txt) reproduce three important limits:

| Experiment | Observed result | What it establishes |
| --- | --- | --- |
| Wait for A and B, where A is true before a phase boundary and B is true afterward | `.completed`; at return A=false, B=true; A evaluated once | Separate expectations can complete without their predicates ever being simultaneously true |
| Invert a predicate that is true for a 100 ms interval | `.completed`; three evaluations; violation not detected | Inverted predicate polling can miss a transient violation between observations |
| Wait on an always-false predicate without a delegate or assertion | `.timedOut`; the containing test passed | A waiter timeout is not inherently a recorded test failure |

All three probe tests completed with zero recorded failures. The third intentionally lacks a timeout assertion to demonstrate the problem. The first asserts that the observed completion has no corresponding conjunction. The second records the detection outcome without treating a particular sampling cadence as a permanent API contract.

The phase clock starts at the first predicate observation so runner startup cannot consume the initial phase. An earlier fixed short startup window timed out; the revised probe removes that confound. These results support specific synchronization counterexamples, not a universal polling interval. The log's three evaluations over the inverted wait must not be promoted into a guaranteed frequency for other XCTest APIs or platforms.

## What the builtins actually establish

| Primitive | Supported interpretation | Unsupported inference |
| --- | --- | --- |
| `exists` | An element matches in the current UI hierarchy | Visible, enabled, complete, correct document or stable until action |
| `isHittable` | XCTest can compute a usable hit point at the observed location | The app accepted the intended operation or the state will persist |
| `waitForExistence`, `waitForNonExistence`, key-path `wait` | A specified property condition was observed before timeout; Boolean result | Timeout automatically fails; the condition remains true; absence proves prior presence |
| `XCTNSPredicateExpectation` | Predicate success fulfills the expectation | Sustained stability or repeated revalidation after fulfillment |
| `XCTWaiter` over multiple expectations | Each expectation fulfilled, optionally in a required order | All conditions hold together at return |
| Inverted predicate expectation | No sampled fulfillment during the bounded wait | No transient violation occurred anywhere in that interval or afterward |
| `tap`, `typeText`, gestures | Query resolution and event synthesis, with API-specific preconditions | Domain-level success, exactly one app effect, or persistence |
| `firstMatch`, index selection | A chosen match, with deliberately weakened identity/uniqueness checks | The intended business object was uniquely identified |
| Snapshot or screenshot | Captured hierarchy attributes or pixels | A reservation on the future UI, or agreement with a separately read store |
| `launch`, `activate`, application state | Lifecycle/event-readiness guarantees | Fixture readiness, profile reset, restored permissions or ready web content |
| `XCTAssert…`, activities and attachments | Assertion outcomes and diagnostic records | Automatic eventual assertions or coverage of unasserted behavior |
| `measure` and metrics | Measurements for configured intervals and targets | The test name determines the operation/process being measured |

The following sections provide the contracts and the concrete Firefox implications behind this table.

## Query resolution can change identity without using a stale snapshot

The installed `XCUIElement` header describes elements as information needed to dynamically locate UI objects. Event APIs resolve their query and ordinarily report zero or multiple matches as errors. `firstMatch` explicitly stops early and does not detect multiple matches. Index-bound elements select by the current result index. These are materially different identities. See [XCUIElement.h:42](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElement.h:42), [XCUIElement.h:95](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElement.h:95), [XCUIElementTypeQueryProvider.h:98](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElementTypeQueryProvider.h:98), [XCUIElementQuery.h:31](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElementQuery.h:31).

For example, `rows.element(boundBy: 0)` can resolve to record A during a label check and record B during a later tap if rows reorder. Every individual query may be fresh. Recreating the same positional query immediately before tapping does not fix the weak identity. Conversely, retaining an `XCUIElement` does not prove the test is retaining an immutable tree.

`allElementsBoundByIndex` immediately enumerates a population but returns index-bound handles. `allElementsBoundByAccessibilityElement` binds to the resulting accessibility elements instead; it still does not promise those elements survive view replacement or correspond permanently to the same business record. Neither array freezes the application or makes subsequent attribute reads atomic. See [XCUIElementQuery.h:48](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElementQuery.h:48).

There is also harness-level caching of a **decision**, independent of Apple's internal caches. `Selector.anyById.element(in:)` checks whether a button exists once and otherwise returns a static-text query. Waiting afterward on that returned query does not repeat the button-versus-text choice. Its `query(in:)` counterpart uses an identifier predicate across all types, so the two resolver paths do not even describe exactly the same population. See [SelectorHelper.swift:66](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/Selectors/SelectorHelper.swift:66), [SelectorHelper.swift:174](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/Selectors/SelectorHelper.swift:174).

Use page/window/document scoping and stable record identifiers. Check expected cardinality when uniqueness matters. A cardinality check followed by action remains a time-of-check/time-of-use gap, so the action's outcome must identify the affected object as well.

## Snapshots and automatic waiting are not a transaction

Apple's historical architecture describes accessibility snapshots, remote query evaluation, reduced snapshot payloads and a first-match optimization that can avoid snapshots. This supports the presence of snapshot machinery beneath ordinary queries, while disproving the simplistic model that every API always retrieves a full tree. It does not specify the installed version's cache duration or invalidation protocol. [Apple WWDC17 query architecture](https://devstreaming-cdn.apple.com/videos/wwdc/2017/409cjm7echviyzl/409/409_whats_new_in_testing.pdf?dl=1).

The existing local Bookmarks test activity trace includes this sequence within a tap: wait for app idle, find the target, check interrupting elements, synthesize the event, wait for app idle. Apple's earlier description of UI event APIs presents the same broad structure. That is evidence that automatic synchronization is doing real work. It does not establish a transaction spanning later assertions and asynchronous app effects. [Apple WWDC15 event steps, PDF pages 216–219](https://devstreaming-cdn.apple.com/videos/wwdc/2015/406o0doszwo8r15m/406/406_ui_testing_in_xcode.pdf?dl=1).

Consider a delayed share-item computation: Firefox can handle input while that computation is pending; a toolbar can remain available while a new document is loading. Framework idleness cannot tell the test which document generation or payload bytes are intended unless that information is part of an explicit contract. This is a semantic limitation, without needing to assert which timers, queues or network tasks a particular XCTest version monitors.

The pipeline has several distinct observations:

| Moment | Evidence | Possible change before the next moment |
| --- | --- | --- |
| Readiness probe | A matching control exists | Page changes or another control takes its identity |
| Action resolution | A query produces an actionable target | UI layout or application state changes |
| Event delivery | Input is synthesized | Handler schedules work, rejects the request or operates on different state |
| Outcome observation | A label or destination appears | Persistence fails, a later update reverts it, or metadata and content diverge |

A single snapshot can make related hierarchy attributes more internally coherent than independent property reads. It cannot turn those four moments into one operation or synchronize the accessibility tree with persisted data and rendered pixels. Distinguish stale captured data, fresh-but-wrong matching, observations from different moments, and discrepancies between UI projection and underlying state. All four can look like a “stale element” flake but require different repairs.

## Existence and actionability waits prove only their predicates

`waitForExistence(timeout:)` returns false when its condition is not met. The newer key-path wait similarly waits for equality and returns a Boolean. Neither is an assertion by itself. `exists` does not establish hittability; `isHittable` concerns a hit point, with offscreen/covered elements behaving differently from existing ones. An interaction may scroll an offscreen element into view even when a prior `isHittable` read was false. See [XCUIElement.h:53](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElement.h:53), [Apple's key-path wait](https://developer.apple.com/documentation/xcuiautomation/xcuielement/wait(for:toequal:timeout:)), [Apple's hittability contract](https://developer.apple.com/documentation/xcuiautomation/xcuielement/ishittable).

Therefore adding a mandatory hittability wait before every tap can reject a legitimate offscreen interaction unless the harness deliberately scrolls first. Conversely, treating a successful hittability wait as a navigation oracle is too weak. `isEnabled` is a separate exposed attribute; a helper should state which preconditions it actually checks. [XCUIElementAttributes.h:52](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElementAttributes.h:52)

Firefox's `waitAndTap` waits for existence, then invokes `tap`; it does not verify an effect. `mozWaitElementEnabled` checks existence, hittability and enabled state and asserts waiter completion—a stronger precondition, still without a postcondition. See [XCUIElementHelpers.swift:169](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:169), [BaseTestCase.swift:695](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:695).

Negative waits are especially easy to overinterpret. `mozWaitForElementToNotExist` immediately succeeds if the element is already absent. That proves neither that a deletion occurred nor that the selected item ever existed. `waitUntilPageLoad` additionally permits both missing-spinner and spinner-disappearance timeouts without a required failure. A valid completion contract needs a known starting state and the expected document/request identity, not simply absence of a generic progress indicator. See [BaseTestCase.swift:355](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:355), [BaseTestCase.swift:488](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:488).

## Predicate success is latched and compound waits can mix states

The installed `XCTNSPredicateExpectation` header explicitly says successful predicates are expected to remain true and are not evaluated again; setting `expectedFulfillmentCount` does not change this class's behavior. A handler can further gate fulfillment, but sustained validity is not supplied automatically. See [XCTNSPredicateExpectation.h:62](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTNSPredicateExpectation.h:62).

The logical distinction is:

```text
separate expectations:  (there exists t1: A(t1)) AND (there exists t2: B(t2))
simultaneous state:     there exists t: A(t) AND B(t)
sustained state:        for all t in the required interval: A(t) AND B(t)
```

The local probe demonstrates that the first does not imply the second. `enforceOrder` constrains fulfillment order; it does not require earlier predicates to remain true. Firefox's `waitForElementsToExist` has the analogous issue directly in its loop: it moves past each successful element and never rechecks earlier ones. See [BaseTestCase.swift:762](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:762).

One block predicate that calls several element properties improves grouping but does not guarantee one app-side observation. Its body can read A, then B after the app changes. A format-string predicate evaluated on an `XCUIElement` is also not a documented multi-property transaction. This differs from filtering already captured attributes. Requiring two successful polls reduces some transients but cannot prove uninterrupted truth between samples.

The current General-section helper's comment promises to wait until the table stops moving, but the implementation waits for one successful geometric relation. It is neither an explicit settled-frame detector nor a semantic section-membership assertion. See [SettingScreen.swift:401](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/SettingScreen.swift:401).

Where possible, expose a read-only observation containing an immutable record/document identity, phase and generation from the app's authoritative state. Use generation changes to invalidate partial observations. Otherwise define the sampled stability window honestly, collect the evidence, and verify the subsequent action's outcome.

## Inverted expectations provide bounded sampled evidence

An inverted expectation succeeds when it remains unfulfilled through the timeout. For an event-driven expectation that can observe every relevant event, that can establish a useful bounded event absence. For an `XCTNSPredicateExpectation`, observations are sampled. A violation between evaluations can disappear without fulfilling the expectation. The 100 ms pulse in the local probe did exactly that. See [XCTestExpectation.h:35](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTestExpectation.h:35).

Firefox has a stronger-than-usual helper worth preserving: `BrowserScreen.assertAdPlacementsAre` first waits for expected content/placements, then uses an inverted predicate for a one-second stability check. `TrackingProtectionTests.testBlockAdsAppliesToNewlyOpenedPublisherTabs` exercises it. This is useful bounded evidence, but its sequential element reads and sampled inverted wait do not prove uninterrupted stability, nor do they exclude a later reload. See [BrowserScreen.swift:271](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/BrowserScreen.swift:271), [TrackingProtectionTests.swift:656](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/TrackingProtectionTests.swift:656).

For a requirement such as “an ad never flashes during reload,” use an instrumented rendering/event trace or appropriately sampled visual evidence with a declared detection limit. Do not relabel a sampled accessibility absence as continuous visual absence. For “final document has no ads,” define completion of the relevant document/blocklist generation and assert the final content instead.

## Waiter failures must reach the test result

`XCTWaiter` can be used without a delegate. Its result describes timeout, ordering failure, inverted fulfillment or interruption. `XCTestCase` supplies failure reporting when it participates as the waiter delegate; merely executing an independent waiter inside a test method does not connect that behavior. The local timeout probe demonstrates this distinction. [Apple's waiter contract](https://developer.apple.com/documentation/xctest/xctwaiter), [XCTWaiter.h:29](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTWaiter.h:29).

MappaMundi's `waitOrTimeout` does inspect the result and calls its timeout handler, so it would be wrong to accuse that function of discarding timeouts. Its weakness is that destinations are allowed to have no condition and successful conditions provide only their own limited evidence. Firefox's TabTray entry recorder, in contrast, explicitly discards `XCTWaiter`'s result before storing the current cell count as model state. See [Wait.swift:35](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/Wait.swift:35), [registerTabTrayNavigation.swift:93](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerTabTrayNavigation.swift:93).

`continueAfterFailure = false` only helps once a failure has been recorded. It cannot rescue ignored Boolean waits, omitted assertions or reports containing violations. A required helper should fail explicitly and stop its own control flow, preserving the caller's location. Optional probes should remain distinguishable and return structured outcomes such as absent, timeout and unreadable rather than silently converting them all to success or false. See [BaseTestCase.swift:249](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:249), [Apple's failure-continuation setting](https://developer.apple.com/documentation/xctest/xctestcase/continueafterfailure).

## Gesture retries and coordinates need effect checks

`tap()` sends input to a computed hittable point; `typeText()` requires keyboard focus on the element or a descendant. Neither verifies a saved record, a navigation destination or the final input value. See [XCUIElement.h:103](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElement.h:103), [XCUIElement.h:136](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElement.h:136).

`XCUICoordinate` is dynamic relative to its referenced element, not inherently a permanently frozen screen point. That corrects another common simplification. But a coordinate tap still does not prove the intended control received the event. An overlay can occupy the coordinate or the semantic target can change. Firefox's force-tap fallback expressly uses the center coordinate after `isHittable` returns false. See [XCUICoordinate.h:22](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUICoordinate.h:22), [XCUIElementHelpers.swift:10](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:10).

`tapWithRetry` repeats while the source remains hittable. A source remaining actionable does not prove that its first action failed. The helper can repeat an accepted operation if its visible effect is delayed. `tapUntilElementDisappears` similarly treats disappearance as success, including the case where the target was absent before the tap; it also ignores a failed hittability wait. See [XCUIElementHelpers.swift:96](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:96), [XCUIElementHelpers.swift:267](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:267).

Retry only after resolving whether the effect occurred, and only when repetition is safe for that operation. A state-setting interaction should verify the desired value; a creation/submission should use a unique operation identity and verify cardinality. Without those guarantees, an ambiguous event outcome should remain an error rather than inviting another tap.

## Focus probing and actor isolation do not freeze the target app

Firefox reads `hasKeyboardFocus` using string-based KVC and uses the same key in predicates. The installed public attributes expose `hasFocus`, but do not define a public `hasKeyboardFocus` contract. Do not assume the two concepts are interchangeable. The KVC lookup is an implementation dependency whose platform behavior needs verification. See [XCUIElementHelpers.swift:201](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:201), [XCUIElementAttributes.h:67](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElementAttributes.h:67).

The `as? Bool ?? false` expression does not make unknown keys safe: Foundation's default undefined-key handling raises an Objective-C exception before the optional cast. It only supplies false for a returned nil/non-Bool value. Whether XCUIElement overrides that behavior for this key is separate. [Apple's KVC lookup contract](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/KeyValueCoding/BasicPrinciples.html).

Even a valid focus read can become false before typing. `LoadURLByTyping` ignores the Boolean from `tapAndTypeTextWhenFocused` and then sends Return. A subsequent built-in event can report failure, but there is no required assertion that the intended URL was entered before submission. See [registerUrlBarNavigation.swift:34](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerUrlBarNavigation.swift:34), [XCUIElementHelpers.swift:313](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:313).

The modern async expectation API evaluates predicates on the main actor in the documented Swift usage. That is the test process's actor; UI tests run separately from Firefox. Actor isolation helps the test code obey its own concurrency rules, but it does not serialize the app's reducers, WebKit processes, accessibility observations and event delivery into one transaction. Blocking waits in an async context also need the API's async-safe alternative. [Apple's predicate expectation](https://developer.apple.com/documentation/xctest/xctnspredicateexpectation), [UI tests run in a separate process](https://developer.apple.com/library/archive/documentation/DeveloperTools/Conceptual/testing_with_xcode/chapters/09-ui_testing.html).

## Screenshots can measure an overlay or turn unreadable data into a passing value

Apple's screenshot header explicitly describes captures as what appears on screen, including an occluding window when a covered window is captured. An element screenshot therefore should not be assumed to isolate the element's own rendering. Its pixels, an accessibility label and a later frame read are also separate evidence. See [XCUIScreenshotProviding.h:16](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIScreenshotProviding.h:16).

The attributes exposed through `XCUIElementAttributes` are accessibility data. In particular, `.label` is not an independent reading of visible pixels. The comment in `A11yUtils` calling it a visible UI label overstates what that property proves. A populated label can coexist with a rendering problem, and a semantic accessibility hierarchy need not mirror the visual view hierarchy one-for-one. See [XCUIElementAttributes.h:30](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElementAttributes.h:30), [A11yUtils.swift:25](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11yUtils.swift:25).

There is a concrete conditional false-pass path in `NightModeTests.testWebsiteDarkModeOption`: `BrowserScreen.assertWebContentIs(dark: true)` accepts mean luminance below 0.35. `sampledRGBAPixels` returns an empty array if image conversion or bitmap-context creation fails; `averageLuminance` maps that to **0**, which satisfies the darkness predicate. A valid but dark placeholder/overlay can also satisfy a brightness threshold without proving the expected page rendered in dark mode. See [NightModeTests.swift:48](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/NightModeTests.swift:48), [BrowserScreen.swift:127](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/BrowserScreen.swift:127), [XCUIElementHelpers.swift:329](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:329), [XCUIElementHelpers.swift:380](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:380).

The failure path is conditional: an underlying screenshot API error that records a test failure would still fail the test. The defect is that the helper's own unreadable-image path returns a valid-looking measurement. Earlier/later light-mode checks do not exclude a transient unreadable capture during the dark-mode phase. Return an explicit unreadable outcome, require valid pixels and the intended document identity, and assert the visual property against a suitable region or reference.

## Launch and foreground state do not establish isolation

`launch` synchronously starts a fresh process and makes it ready to handle events; `activate` may reuse the running process. The application-state property is passively observed and updated asynchronously, with specific post-launch/termination guarantees. Those contracts do not erase persisted profiles, keychain data, web stores, permissions or external Files destinations. See [XCUIApplication.h:46](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIApplication.h:46), [XCUIApplication.h:65](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIApplication.h:65), [XCUIApplication.h:104](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIApplication.h:104).

Firefox's background/reentry helper discards the wait for suspended state, then waits for foreground on return. That does not prove suspension occurred, a required inactivity boundary elapsed in the intended lifecycle state, or restoration content is ready. See [BaseTestCase.swift:65](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:65).

The Fenix pattern of declaring a cleanup boundary and probing stores before/after execution addresses this gap more directly. A UI anchor can confirm a page exists while residual records remain elsewhere. An iOS equivalent needs explicit reset completion and isolation assertions, including exclusions for external state. A new `XCUIApplication` proxy does not constitute such a reset.

## Measurement APIs can faithfully measure the wrong process and interval

`testPerfHistory1openMenu` opens History before its `measure` closure. In addition, it constructs parameterless `XCTCPUMetric`, `XCTMemoryMetric` and `XCTStorageMetric`. The installed headers specify the **current process** for these initializers. In this UI test, that is the runner. Separate application-targeted initializers exist. See [PerformanceTests.swift:161](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PerformanceTests.swift:161), [XCTMetric.h:332](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTMetric.h:332), [XCTMetric.h:349](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTMetric.h:349), [XCTMetric.h:366](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTMetric.h:366), [XCTMetric+UIAutomation.h:16](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTMetric+UIAutomation.h:16). [Apple CPU initializer](https://developer.apple.com/documentation/xctest/xctcpumetric/init()), [Apple memory initializer](https://developer.apple.com/documentation/xctest/xctmemorymetric/init()).

Consequently, the current configuration cannot be interpreted as Firefox's total CPU/memory/storage cost of opening History. Wall-clock timing includes the measured driver/query work and any synchronous waiting in that interval; it does not retroactively include navigation outside it. Using `application: app` corrects the selected app process, but still does not automatically aggregate all WebKit/helper processes. Define that boundary separately.

Performance measurement also invokes the block repeatedly and discards its first iteration. The installed options document this as `iterationCount + 1` invocations. The framework does not infer or reconstruct a clean source page for each invocation. A warm-cache test and a cold-navigation test need different explicit setup, and effectful measure blocks can accumulate state. See [XCTMeasureOptions.h:45](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTMeasureOptions.h:45), [Apple's iteration contract](https://developer.apple.com/documentation/xctest/xctmeasureoptions/iterationcount).

For opening latency, measure the action through a specified destination/content completion. For resource use, select the intended processes. For app-internal timing, use meaningful signpost intervals, while keeping an independent end-to-end outcome assertion. A responsive main thread or first rendered frame remains a narrower milestone than loaded and correct content.

## Polling frequency and logging change the observation process

Firefox's helpers often sleep 10 ms between reads, but that is not a 100 Hz sampling guarantee. Each `exists`, frame, screenshot or other remote operation has its own latency and may wait internally. The total interval includes that work. A timeout checked only after a remote read cannot cancel a read already in progress. `Date`-based elapsed calculations also use wall-clock time; a monotonic clock is preferable for deadlines. See [BaseTestCase.swift:333](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:333).

Repeated full snapshots and screenshots can add work and alter scheduling. A timing-sensitive failure disappearing when logging is enabled is evidence to investigate, not proof that a locator became correct. Record the duration of observations, their scope and identity, and distinguish an observation timeout from confirmed absence. Do not add more expensive polling merely to obtain more samples.

`debugDescription` is diagnostic data, not a supported parser contract. Likewise, an `XCTContext` activity or attachment does not assert anything. `performAccessibilityAudit` does record issues by default, whereas Firefox's custom label report does not; broad issue-handler exclusions can weaken the former as well. See [XCUIElement.h:76](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElement.h:76), [XCUIApplication.h:142](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIApplication.h:142), [A11yUtils.swift:101](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11yUtils.swift:101).

## Required contracts above the framework

The useful unit of automation is an observed operation with explicit identity and effects:

1. Establish the source state and document/record identity, including required fixture or cleanup completion.
2. Resolve a narrowly scoped locator, checking cardinality and the operation's actual preconditions.
3. Execute the interaction and record whether its outcome is known, failed or ambiguous.
4. Observe the destination for the same operation/document generation; invalidate partial observations if the generation changes.
5. Verify the business effect independently: matching filter results, both persisted copies, saved content, or the intended store mutation.
6. Commit navigator state only after the required observations succeed; preserve bounded sampled stability as exactly that.

This extends the Fenix checkpoint/state-probe approach rather than treating it as inherently race-free. Its sequential observations and identification-only fast path need the same scrutiny. No finite set of UI samples can guarantee an app never changes later. Stronger guarantees require app-side phase/generation evidence and a well-defined completion boundary, with UI observations verifying the corresponding user experience.

The next iOS experiments should vary one mechanism at a time: reorder equal-looking rows between lookup and tap; delay a share payload while metadata updates; introduce a short forbidden-state pulse; delay a persistence completion after dismissal; fail screenshot conversion only during dark-mode checking; and increase app CPU while keeping runner work constant. Capture operation identity, timestamps, app completion events and test results. These experiments distinguish an unguarded race or ineffective oracle from a framework cache bug; repeated ordinary green runs do not.

## Reproducing the local expectation probe

Run from the audit workspace. This uses the selected Xcode's macOS framework and creates only a local executable under `work`:

```sh
mkdir -p work
probe_frameworks="$(xcode-select -p)/Platforms/MacOSX.platform/Developer/Library/Frameworks"
xcrun swiftc -swift-version 5 -F "$probe_frameworks" \
  -Xlinker -rpath -Xlinker "$probe_frameworks" \
  outputs/XCTestContractProbe.swift -o work/xctest-contract-probe
work/xctest-contract-probe
```

The probe uses the older `recordFailure` reporting API to avoid requiring the Swift assertion overlay in this standalone invocation; compilation emits a deprecation warning. Its execution results are retained above. Treat timing-dependent sampling output as an observation of this runtime, not a portable promise. No production or Firefox test files were changed.
