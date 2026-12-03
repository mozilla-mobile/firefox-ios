# MappaMundi and Firefox iOS UI automation audit

The strongest reliability problem is that navigation intent and observed application state are allowed to diverge. MappaMundi can record arrival without a destination oracle, and Firefox frequently relies on that permissive contract. Separately, several Firefox helpers discard failed probes, some tests produce reports without enforcing their conclusions, and a performance test measures accessibility snapshot work after the navigation it appears to measure.

The Fenix efficiency harness provides a substantially stronger architectural foundation: required page contracts, checkpoints before advancing navigation state, explicit isolation boundaries, and structured attempt evidence. Its implementation still has gaps, notably an identification-only fast path and modeled facts that are not automatically verified against the app. It should be a design reference, not copied as an assumed correctness proof.

This is a static technical evaluation of the local source and resolved dependency. The mechanisms below are code-backed; runtime frequency, affected-test rates, and causal attribution for historical flakes require the experiments specified later. No app code, tests, dependency checkout, or local scheme was changed, and no UI tests were executed for this audit.

The [XCTest and XCUIAutomation deep dive](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/xctest-builtins-technical-audit.md) extends the analysis through Apple's query, waiting, gesture, screenshot, lifecycle and measurement APIs. It includes three executed macOS XCTest probes demonstrating limits of predicate waiting; these are distinct from iOS UI-test reproduction. It also adds the wrong-process metric finding in F9 and unreadable-image false-pass path in F13 below.

The [comparative taxonomy and efficiency evidence](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/efficiency-comparative-taxonomy.md) maps all finding categories to concrete Fenix protections, severity, enforcement scope and residual risks. It traces generated behavior/interaction cases and authored before/after oracles, distinguishes stability from trustworthiness, and identifies remaining zero-iteration and coverage-accounting gaps in efficiency.

The [app redraw and automation race addendum](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/ios-redraw-race-evaluation.md) adds Mozilla history documenting excessive Redux-driven UI updates, current control-replacement paths and existing XCTest activity timing. It gives app-side churn explicit causal weight, credits current mitigations, and explains why coherent snapshots can help without guaranteeing a later action. Exact redraw rates and stale internal cache reuse remain unverified.

## Scope and provenance

| Component | Revision examined |
| --- | --- |
| Firefox iOS monorepo | `a74221b132a95111c85322ae63a420a57303beda` |
| Resolved MappaMundi package | `f56a6e483163a761adc8cd25c337db0ed1eac524` |
| Firefox repository containing the Fenix efficiency harness | `b2cc20d169134292bc346ebcb1d87e3e29b07835` |

The main findings evaluate the current checkout. A [follow-up analysis](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/mappamundi-snapshot-followup.md) traces relevant September 2023 history and adds concrete false-pass and race examples; it does not reconstruct every historical harness version.

The resolved package checkout matches the iOS `Package.resolved` pin. Its Swift package builds `Sources/`; similarly named legacy files outside that directory are not the implementation used for this comparison. The local Fennec scheme has an existing modification, which was preserved. The efficiency subtree has no reported local changes.

The review covers MappaMundi's graph, navigator, edge and wait implementation; Firefox's registration files, base lifecycle, selector and interaction helpers; representative fixture, accessibility, graph, performance and page-object code; and Fenix's navigation, readiness, execution, state-probe and core verb contracts. It is not a verdict on every test method.

A reproducible textual inventory accompanies this report. Across `register*.swift` plus `FxScreenGraph.swift`, it finds 71 screen-registration source sites, one active `onEnterWaitFor` site, and one `onEnter` recorder site. Across the XCUITests subtree it finds 401 `nowAt` sites and eight explicit `.snapshot()` sites. These are source-site counts, not unique runtime nodes, execution coverage, or defect counts. Registration loops, duplicate names and conditional branches prevent interpreting 71 as a runtime graph size. Inline waits and assertions inside gestures are not counted as entry contracts.

## What the snapshot concern does and does not establish

Three different objects must be distinguished:

| Object or operation | Meaning | Relevant risk |
| --- | --- | --- |
| `XCUIElement` backed by a query | A handle through which XCTest resolves and queries UI state | Ambiguous identity, positional retargeting, and changes between observation and action |
| `XCUIElementSnapshot` | Captured attributes and descendant hierarchy | A claim about the capture, not a guarantee about a later interaction |
| `allElementsBoundByIndex` | Immediate query evaluation producing index-bound element handles | Membership is enumerated at one time; index meaning can change as the UI changes |

Apple documents `exists` against the current hierarchy, explicitly distinguishes existence from hittability, and documents that index-bound arrays evaluate immediately. `firstMatch` intentionally avoids uniqueness checking; Apple recommends `.element` when a unique match must be enforced. These contracts do not make an existence read followed by a tap atomic. [Apple on existence](https://developer.apple.com/documentation/xcuiautomation/xcuielement/exists), [hittability](https://developer.apple.com/documentation/xcuiautomation/xcuielement/ishittable), [index-bound results](https://developer.apple.com/documentation/xcuiautomation/xcuielementquery/allelementsboundbyindex), [first match](https://developer.apple.com/documentation/xcuiautomation/xcuielementtypequeryprovider/firstmatch), [snapshots](https://developer.apple.com/documentation/xcuiautomation/xcuielementsnapshot).

MappaMundi's compiled `Sources/` does not call `snapshot()` or enumerate `allElementsBound…`. It retains `XCUIElement` handles and evaluates XCTest predicates. **This does not mean the execution beneath those calls is snapshot-free.** Apple's own explanation of XCTest query execution describes accessibility snapshots, remote query evaluation, reduced snapshots and a first-match optimization that can eliminate snapshots. It does not establish the precise cache lifetime or execution path of every query in the installed Xcode version. [Apple's WWDC17 query architecture, PDF pages 102–144](https://devstreaming-cdn.apple.com/videos/wwdc/2017/409cjm7echviyzl/409/409_whats_new_in_testing.pdf?dl=1).

The second pass confirms explicit snapshot traversal in the current share-sheet helper, snapshot-based fixture/performance assertions, and a September 2023 change (`afaea52a55`) that introduced local snapshots for element assertions. The evidence supports snapshot use in the harness and snapshot machinery beneath XCTest; it does **not** yet establish a long-lived cached tree in MappaMundi or prove stale-cache reuse caused particular flakes. The [follow-up](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/mappamundi-snapshot-followup.md) distinguishes these cases and shows the historical readiness regression.

The broader concern is supported: insufficient readiness barriers, positional identity, discarded wait results, and interaction retries can produce timing-dependent or misleading success. Explicit snapshots exist in Firefox's fixture/performance tests and a share-sheet helper. Those uses need individual analysis, rather than a blanket ban on snapshots.

## Findings in MappaMundi and its Firefox integration

### F1 High priority Navigation success does not require observed arrival

**Evidence.** `goto` executes `leave`, calls `enter`, then assigns `currentGraphNode = nextScene`. `enter` checks a condition only if the destination supplied one. `nowAt` assigns the graph node directly, without checking the UI, running entry recorders, or repairing return history. Initial navigator construction also does not run the regular entry wait. See [MMNavigator.swift:146](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:146), [MMNavigator.swift:325](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:325), [MMNavigator.swift:257](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:257).

In the primary Firefox graph, Settings, BrowserTab, NewTabScreen, URLBarOpen and many other nodes have no required arrival contract. Settings' outgoing actions use the first table, so finding a familiar row on an unintended table can conceal an earlier navigation error. See [registerSettingsNavigation.swift:10](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerSettingsNavigation.swift:10), [registerToolbarNavigation.swift:55](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerToolbarNavigation.swift:55), [registerUrlBarNavigation.swift:31](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerUrlBarNavigation.swift:31).

**Failure mechanism.** A gesture can execute without achieving its intended transition. The graph still advances. If the next action or final assertion accepts controls shared by the actual and expected screens, the test can pass without proving the intended journey. Other tests fail later with a misleading missing-element error. A `goto` to the already-tracked node provides no fresh arrival check.

**Boundary.** A recorded XCTest failure is still a failure. Firefox's base class sets `continueAfterFailure = false`; this finding is about missing or insufficient checks, not a claim that MappaMundi automatically turns recorded failures green. The library also has no success/failure return controlling its state update independently of XCTest's failure policy.

**Correction.** Require a source checkpoint and a destination identity/readiness contract. Commit tracked state only after the destination succeeds. Replace `nowAt` with verified adoption, with an explicitly named unsafe escape hatch only for narrowly documented cases. Separate “navigation action attempted” from “arrival verified” in logs.

### F2 High priority URL loading contracts are weaker than their names imply

There are three connected defects:

1. `openURL` stores `waitForLoading` and runs `LoadURLByTyping`. The registration for that action does not chain `Action.LoadURL` or declare a final screen. After typing Return, MappaMundi can fall back to its retained recent screen, which need not be BrowserTab. The separate `Action.LoadURL → WebPageLoading` registration does not automatically connect an action with a similar name. See [FxScreenGraph.swift:315](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/FxScreenGraph.swift:315), [registerUrlBarNavigation.swift:34](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerUrlBarNavigation.swift:34), [registerMiscellanousActions.swift:9](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerMiscellanousActions.swift:9), [MMNavigator.swift:182](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:182).
2. `WebPageLoading` has its entry wait commented out. Its conditional no-op edges classify the next node using `waitForLoading`, not an observation of page completion. See [registerCommonNavigation.swift:10](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerCommonNavigation.swift:10).
3. `BaseTestCase.waitUntilPageLoad` waits optionally for an indicator, then optionally for its disappearance with `failOnTimeout: false`. It ignores the disappearance result. The function can return both when the indicator never appeared and when it remained present through the timeout. See [BaseTestCase.swift:488](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:488).

**Consequence.** A caller's “load finished” assumption is unsupported. An old document, a blank browser surface or a new document still being populated may satisfy a weak downstream check. This is a synchronization and oracle defect even if ordinary runs happen to succeed.

**Correction.** Give typing/submission an explicit destination and verify the submitted URL or navigation identity plus fixture-specific content. An indicator's absence alone cannot establish which document loaded. Use a unique fixture token or request identity to prevent an old page from satisfying the check. Deliberately waiting for an authentication prompt should have its own observable destination contract.

### F3 High priority Failed probes are discarded by required operations

`waitUntilHittable`, `waitUntilGone`, `waitForFrameToSettle`, `tapUntilElementDisappears` and focus helpers return Booleans and are marked discardable. That is reasonable for optional probes, but required operations must consume their results. See [XCUIElementHelpers.swift:206](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:206).

Concrete instances:

- `AddCreditCardScreen.tapSaveAndWaitForFormToClose` ignores `tapUntilElementDisappears` returning false. A form that stays open can therefore produce a normal return from a method whose name promises closure. [AddCreditCardScreen.swift:151](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/AddCreditCardScreen.swift:151)
- The TabTray entry recorder ignores `XCTWaiter`'s result, then reads the cell count into `userState.numTabs`. A timeout is not asserted there. [registerTabTrayNavigation.swift:93](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerTabTrayNavigation.swift:93)
- `LoadURLByTyping` ignores the focus helper's Boolean before issuing Return. A subsequent XCTest action may fail, but the failed focus contract is not directly enforced. [registerUrlBarNavigation.swift:38](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerUrlBarNavigation.swift:38)
- Several share tests ignore `waitForFrameToSettle`. The helper itself accepts two equal frame readings roughly 100 ms apart; that is not proof of content completion, semantic stability or successful action delivery. [ShareToolbarTests.swift:408](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/ShareToolbarTests.swift:408), [XCUIElementHelpers.swift:247](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:247)

**Correction.** Separate nonasserting `probe… -> Bool` APIs from required `require… throws` operations. Required operations should terminate their control flow on failure, preserve the caller's source location, and attach the failed predicate. Make ignored results a lint error for required waits. A settling predicate should be tied to the next operation and followed by an outcome assertion.

### F4 High priority Accessibility reports can look like passing accessibility tests

`testSettingsMainMenuAccessibilityLabels` collects missing labels and attaches a report, without asserting that the result is empty. `A11yUtils.generateAndAttachReport` also records no test failure when the collection is nonempty. See [A11ySettingsTests.swift:26](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11ySettingsTests.swift:26), [A11yUtils.swift:101](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11yUtils.swift:101).

The collector excludes unlabeled elements with empty identifiers, skips disappeared elements, and accepts an empty input collection. Consequently, an empty report can mean “nothing relevant was inspected” or “unlabeled elements were excluded.” The helper nevertheless emits an all-elements-labeled success message. Repeated index-bound enumeration can also inspect a changing population without a stable coverage denominator. See [A11yUtils.swift:21](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11yUtils.swift:21).

**Consequence.** This is a concrete false-pass mechanism for a test interpreted as enforcing label correctness. It is distinct from the separate tests that call `performAccessibilityAudit()` and fail on errors.

**Correction.** Decide whether these are informational collectors or release-gating tests. For gating, require the intended page fingerprint, a meaningful inspected population, explicit inclusion/exclusion policy, and an assertion on violations. Report inspected, excluded and disappeared counts. Empty or incomplete observation must not be described as universal success. An identifier is not a prerequisite for needing an accessible label.

### F5 High priority Model updates can encode intended effects instead of observed effects

The regular-mode and private-mode selection actions both invert `userState.isPrivate`. Selecting a mode is idempotent in intent; inversion is not. Selecting Regular twice can flip the model on the second call even if the UI remains Regular. Experiment selectors repeat the pattern. See [registerTabTrayNavigation.swift:74](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerTabTrayNavigation.swift:74).

More generally, MappaMundi's state recorders may write arbitrary expected values and its conditional edges then trust those values. `ScreenGraphTest.testSimpleToggleAction` asserts the model's `nightMode`, while the action recorder itself sets that field before the tap. This is a valid way to test bookkeeping, but not an independent proof that the app's visual or behavioral night mode changed. See [ScreenGraphTest.swift:80](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/ScreenGraphTest.swift:80), [ScreenGraphTest.swift:169](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/ScreenGraphTest.swift:169).

**Correction.** Distinguish requested state, planned effects and observed state. For mode selection, verify selected control state plus a mode-specific UI anchor, then store the observed mode. For a behavior test, assert the actual rendering or browser behavior, not the variable the driver just assigned. Include an idempotence test for repeated selection.

### F6 Medium priority Locator shortcuts hide identity ambiguity

Examples include first-table settings lookup, first navigation-bar/back-button lookup, first web-view/link/image lookup, and broad predicates resolved with `element(boundBy: 0)` or `firstMatch`. See [registerSettingsNavigation.swift:10](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerSettingsNavigation.swift:10), [FxScreenGraph.swift:150](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/FxScreenGraph.swift:150), [registerToolbarNavigation.swift:103](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerToolbarNavigation.swift:103), [SelectorHelper.swift:72](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/Selectors/SelectorHelper.swift:72).

`Selector.anyById` selects button versus static text based on a single immediate existence check. If its returned handle is retained while the UI variant changes, its fallback decision is not reevaluated simply because a caller later waits on that handle. `actionSheets(titled:)` selects any existing sheet without filtering by title on that branch. These are concrete semantic-resolution weaknesses, not proof that every use is wrong.

**Failure mechanism.** A locator can freshly resolve to the wrong current element. That differs from stale data but can look identical in a test trace. Broad label matching and positional selectors can continue working when the intended control changes, masking accessibility regressions or directing actions to an unintended surface.

**Correction.** Use a stable semantic identifier within a verified container; enforce cardinality where uniqueness is part of the contract. Reevaluate dynamic fallback strategies during polling and immediately before use. Positional selection is acceptable when the test intentionally verifies an ordered collection and checks the identity of the selected item. Do not replace every `.element` with `.firstMatch` for speed.

### F7 Medium priority Interaction recovery can change the behavior being tested

`tap(force: true)` substitutes a coordinate tap when XCTest reports the element is not hittable. `tapUntilElementDisappears` and focus helpers repeat interactions. These may be pragmatic platform workarounds, but they can also hit underlying UI, overshoot a transition or hide a dropped first interaction. See [XCUIElementHelpers.swift:10](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:10), [XCUIElementHelpers.swift:264](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:264).

A coordinate synthesized from an earlier frame is particularly sensitive to moving sheets. Freshness and hittability checks reduce risk but do not create an atomic observation/action transaction. A successful action call is still not proof of its domain effect.

**Correction.** Distinguish setup recovery from the action under test. Permit bounded recovery only where repeated execution is safe, record every attempt and fallback, and assert the final state. A test of one-tap behavior must fail when its first tap is ineffective rather than silently testing eventual success after several taps. Keep approved coordinate workarounds local to a known OS/control issue.

### F8 High priority App reset leaves state outside its verified boundary

The normal Firefox lifecycle launches with `ClearProfile`, creates a fresh graph and terminates the app afterward. That mitigates cross-test graph reuse; it does not establish complete app or simulator isolation. See [BaseTestCase.swift:51](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:51), [BaseTestCase.swift:205](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:205), [BaseTestCase.swift:249](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:249).

`UITestAppDelegate` explicitly documents that `ClearProfile` does not clear `UserDefaults.standard` or `WKWebsiteDataStore`. Separate opt-in flags address particular cases. The web-data removal callback is empty, so launch continues without a completion barrier. Reset also swallows individual document-deletion errors. See [UITestAppDelegate.swift:239](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Application/UITestAppDelegate.swift:239), [UITestAppDelegate.swift:259](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Application/UITestAppDelegate.swift:259).

**Failure mechanisms.** Residual web data or preferences can satisfy a test's setup accidentally. An asynchronous clear can overlap the beginning of a test. Cleanup that fails silently can leave contamination without an explanatory failure. The source establishes these opportunities, not that every existing test is contaminated.

**Correction.** Declare the state footprint of each suite or case. Capture arrival state, establish the required baseline, wait for asynchronous cleanup, verify it, execute, then verify teardown. Record excluded stores explicitly. A UI test runner is a separate process, so Fenix's in-process store probes cannot be transplanted directly: use test-only app instrumentation or a controlled diagnostic channel with completed-operation acknowledgements, plus independent UI oracles for behavior.

### F9 High priority Performance metrics select the wrong interval and process for app behavior

`testPerfHistory1openMenu` navigates to History and waits for its table before entering `measure`. The measured block takes an accessibility snapshot, filters cells, and asserts a count. It therefore measures snapshot/assertion-related work on an already-open screen, not the latency of opening History. Related tests use the same snapshot approach. See [PerformanceTests.swift:161](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PerformanceTests.swift:161).

The same test uses parameterless `XCTCPUMetric()`, `XCTMemoryMetric()` and `XCTStorageMetric()`. The installed Xcode 27.1 headers specify the current process for those initializers, which in this UI test is the runner. Application-targeted initializers are provided separately. These measurements cannot be described as Firefox app resource use merely because the test drives Firefox. Selecting `application: app` also does not by itself establish aggregate WebKit/helper-process coverage. See [XCTMetric.h:332](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTMetric.h:332), [XCTMetric.h:349](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTMetric.h:349), [XCTMetric.h:366](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTMetric.h:366), [XCTMetric+UIAutomation.h:16](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework/Headers/XCTMetric+UIAutomation.h:16).

The fixture tests also count captured hierarchy children, including a history test whose expected totals vary with OS-specific extra children. That is a fragile proxy for database row correctness. A snapshot is legitimate evidence of the hierarchy at capture time; it does not prove all records are rendered, uniquely identified, interactive or stable afterward. See [DatabaseFixtureTest.swift:38](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/DatabaseFixtureTest.swift:38), [DatabaseFixtureTest.swift:63](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/DatabaseFixtureTest.swift:63).

**Correction.** Specify the quantity being measured. For interaction latency, prepare a verified source outside the interval, start measurement at the intended action, and stop at an observable destination/content milestone. Reset the source for each iteration. Report harness-inclusive latency separately from app-internal signpost timing. For fixture integrity, verify record identity/content through a suitable data probe and targeted UI checks, not an untyped total of hierarchy children.

### F10 Medium priority Graph declarations can overwrite each other silently

`addScreenState` writes directly into `namedScenes[name]`, and state edges are keyed only by destination. Duplicate screen names or alternative edges do not receive the explicit structural checks that actions receive. `onEnterWaitFor` also stores a single condition, so calling it twice replaces the first condition rather than composing two requirements. See [MMScreenGraph.swift:64](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMScreenGraph.swift:64), [MMScreenStateNode.swift:57](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMScreenStateNode.swift:57), [MMScreenStateNode.swift:229](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMScreenStateNode.swift:229).

This is exercised by the current source: `PrintPage` is declared twice in `registerMiscellanousNavigation`, and `AddressesSettings` is declared there as well as in settings registration. Some replacements may be intentional compatibility fixes, but silent replacement makes correctness depend on registration order. See [registerMiscellanousNavigation.swift:24](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerMiscellanousNavigation.swift:24), [registerMiscellanousNavigation.swift:62](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerMiscellanousNavigation.swift:62), [registerSettingsNavigation.swift:100](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerSettingsNavigation.swift:100).

**Correction.** Reject duplicate nodes and routes by default. Require explicit route variants or replacement declarations. Use composable `AllOf`/`AnyOf` readiness rules and reject empty contracts for modeled pages. Preserve the original declaration locations in errors.

### F11 Medium priority Visitor callbacks report the previous node

`enter` calls `nodeVisitor(currentGraphNode.name)` before `moveDirectlyTo` assigns `currentGraphNode = nextScene`. The callback therefore receives the old node name while the destination entry processing has just happened. See [MMNavigator.swift:155](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:155), [MMNavigator.swift:371](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:371).

This is a direct trace-labeling defect in the library. It matters if a consumer uses visits for screenshots, coverage or navigation evidence. The sampled Firefox functional code does not establish that this API is currently used for such measurements, so its present suite impact is unproven. Pass the arriving node explicitly and emit the event only after its oracle succeeds.

### F12 Medium priority Retained graph objects and graph reuse need separate treatment

`MMScreenStateNode` owns its `edges`. Each gesture transition closure references `self.name` without a weak capture, producing a node → edge → closure → node ownership cycle. `MMNode.connectedNodes` also holds strong node references; cyclic route topology can retain those graph nodes. `MMGraphNode.map` being weak does not break either cycle. See [MMScreenStateNode.swift:81](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMScreenStateNode.swift:81), [MMNode.swift:22](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNode.swift:22), [MMGraphNode.swift:27](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMGraphNode.swift:27).

These are retention mechanisms visible in the code. Their retained size and effect on long-running test processes need measurement. They do not by themselves show old navigators are reused or prove cross-test behavioral state leakage.

Separately, creating multiple navigators from the same graph shares mutable return nodes, edges and conditional-edge state because graph construction is guarded by `isReady`; new user-state objects do not reset those graph mutations. Firefox's ordinary `setUpScreenGraph` creates a new graph, so that particular reuse hazard is not its default lifecycle. See [MMScreenGraph.swift:202](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMScreenGraph.swift:202), [MMNavigator.swift:346](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:346).

**Correction.** Make graph definitions immutable and navigation history navigator-owned. Avoid self-capturing edge closures when only a name is needed; make graph adjacency ID-based or otherwise break ownership cycles. Add weak-reference/deallocation tests and a two-navigator isolation test before attributing runtime memory growth to this dependency.

### F13 High priority Unreadable screenshots can satisfy the darkness assertion

`NightModeTests.testWebsiteDarkModeOption` calls `assertWebContentIs(dark: true)`, which accepts average luminance below 0.35. The pixel helper returns an empty array when image conversion or bitmap-context creation fails, and `averageLuminance` converts that empty array to 0. The unreadable-image path therefore satisfies the dark-mode condition without valid pixels. An underlying screenshot API failure that already records a test issue would still fail; the conditional false pass concerns the helper's own conversion failures. Earlier/later light-mode assertions do not exclude a transient failure during the dark-mode check. See [NightModeTests.swift:48](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/NightModeTests.swift:48), [BrowserScreen.swift:127](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/BrowserScreen.swift:127), [XCUIElementHelpers.swift:329](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:329), [XCUIElementHelpers.swift:380](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:380).

**Correction.** Represent unreadable image data as a distinct failure, require valid samples, verify the expected document and unobscured region, and preserve the capture used by the assertion. A dark placeholder or overlay can also satisfy a mean-brightness threshold, so document identity and visual readiness remain necessary.

## Comparison with the Fenix efficiency harness

| Contract | Firefox iOS with MappaMundi | Fenix efficiency implementation |
| --- | --- | --- |
| Page identity | Optional entry predicate; many modeled destinations have none | Explicit `IDENTIFIED`, `NAVIGATION_READY`, `INTERACTIVE` profiles |
| Transition commit | Advances after callbacks; no mandatory arrival proof | Normal edge execution verifies checkpoint before `PageStateTracker.arrive` |
| Initial or adopted state | Starting name and `nowAt` are assertions by the driver | Live identification and starting checkpoints, with a fast-path limitation below |
| Graph validation | Silent screen/edge replacement; mutable routing history | Per-test builder, duplicate/unknown-node checks and required verifiers for declared page endpoints |
| Readiness emptiness | No entry condition is accepted | Empty applicable contract fails; predicate exceptions are represented |
| Selector timing | Often retained query handles; mixed direct selectors and helper strategies | Declarative strategies resolved during polling and new operations |
| UI stability | Mostly existence or local helper waits | Fresh readiness probes; still sampled rather than atomic |
| State facts | Mutable driver state often records intent | Typed facts and guarded planning; facts are not inherently app observations |
| Isolation | Launch flags and termination; incomplete reset is not centrally verified | Declared boundary, arrival probes, cleanup checks and attempt finalization |
| Failure evidence | XCTest issues and attachments, plus bespoke reports | Structured command, readiness, state, cleanup and attempt records |
| Recovery | Optional taps, repeated interactions, smoke retry configuration | Explicit verb behavior and no in-process whole-test retry in BaseTest; recovery still needs semantic limits |
| Behavior proof | Depends on each authored test's actual oracle | Also depends on authored or generated behavior oracles; page arrival alone is insufficient |

The central improvement is visible in code. `BasePage.navigateToPage` executes an edge, calls `verifyCheckpoint`, throws on failure, and only then advances the tracker. `NavigationGraph.Builder` validates structure. `PageReadinessContract.evaluate` requires a nonempty applicable rule set. `pageReady` performs selector observations during each evaluation, and core `require` distinguishes unsupported lookup, absence, wrong state and action failure. See [BasePage.kt:230](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/BasePage.kt:230), [NavigationGraph.kt:24](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/navigation/NavigationGraph.kt:24), [PageReadiness.kt:95](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/PageReadiness.kt:95), [Verbs.kt:616](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/core/Verbs.kt:616), [Verbs.kt:45](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/core/Verbs.kt:45).

`StateProbe` contributes a different kind of evidence: real store/runtime values, declared baselines and unreadable values that cannot silently count as clean. `BaseTest` records arrival before cleanup and verifies isolation after setup and cleanup; `EfficiencyTestRule` captures and verifies selected environment properties. Those checks help distinguish “the UI did not show the data” from “the data never existed.” They are isolation and diagnostic oracles, not an automatic behavior oracle for every transition. See [StateProbe.kt:412](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/StateProbe.kt:412), [BaseTest.kt:108](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/BaseTest.kt:108), [BaseTest.kt:205](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/BaseTest.kt:205), [EfficiencyTestRule.kt:74](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/EfficiencyTestRule.kt:74).

### Fenix gaps to address before treating it as the reference implementation

1. **The already-present fast path skips stronger readiness.** `navigateToPage` calls `mozIsOnPageNow`, which uses only `IDENTIFIED`; when the goal constraints pass it returns before the regular destination checkpoint. A skeleton page with an identity anchor can therefore count as navigated even if required interactive content is missing. Honor the requested destination profile on this path before returning. [BasePage.kt:180](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/BasePage.kt:180), [BasePage.kt:326](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/BasePage.kt:326)
2. **Facts remain modeled effects unless independently probed.** `NavigationEdge.traverse` adds/removes declared facts. A successful page checkpoint does not necessarily verify every provided fact. Add fact-specific observers where later routing or assertions depend on factual truth, and keep planned versus observed facts distinguishable. [NavigationEdge.kt:39](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/navigation/NavigationEdge.kt:39)
3. **Freshness does not prove simultaneity or persistence.** Readiness conditions are checked sequentially. One anchor can disappear while another appears; two reads can both be true without a stable combined state. The first successful evaluation does not require a stability interval. Also, an `INTERACTIVE` profile currently evaluates visibility conditions, not universally enabled/hittable controls. Use page-generation or transaction identity where available, or bounded repeated evaluations plus an action outcome for the specific claim. [PageReadiness.kt:115](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/PageReadiness.kt:115), [PageReadiness.kt:160](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/PageReadiness.kt:160), [Verbs.kt:616](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/core/Verbs.kt:616)
4. **Default click still has a weak generic state contract.** `mozClick` supplies no enabled predicate to `require`; `mozClickWhenEnabled` exists separately. Backend behavior varies, so a label such as “clickable” in evidence should not imply a checked enabled/actionability condition. Define verb-specific preconditions and outcome expectations. [BasePage.kt:769](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/BasePage.kt:769)
5. **Global tracker ownership is reset-based.** The graph is per-test, but `PageStateTracker` is a mutable singleton with mutable route/arrival lists. Its design assumes controlled test execution and reset. It is not automatically safe for concurrent tests in one process. [PageStateTracker.kt:26](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/PageStateTracker.kt:26)
6. **Environment restoration has a concrete permission gap.** `EfficiencyTestRule` can grant notifications, but its restoration and restoration verification do not symmetrically restore/check that permission. The harness's execution-contract document already identifies this limitation. Other stores such as Gecko profile data are outside the stated cleanup boundary. Preserve these exclusions when describing isolation guarantees. [EfficiencyTestRule.kt:121](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/EfficiencyTestRule.kt:121), [EfficiencyTestRule.kt:228](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/EfficiencyTestRule.kt:228), [test-execution-contracts.md:1](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/docs/test-execution-contracts.md:1)

These gaps do not erase the architectural benefit. They show why contracts must be tested adversarially and why stronger abstractions still need independent observations.

## Recommended iOS architecture

Retain path planning if it remains useful, but put it behind an executor whose success requires observed arrival. A blanket MappaMundi replacement is unnecessary for the first corrective step; a wrapper can enforce destination checks initially, while a fork or new executor is needed to guarantee checks at every intermediate edge and control internal state commits.

The intended order is:

```text
verify source identity and route preconditions
  resolve the action target in the current UI
  require the target conditions needed by that action
  execute the action
  poll destination identity and required content
  verify relevant state effects and the action outcome
  commit observed navigation state
  emit arrival evidence
```

Keep five responsibilities explicit:

- **Selectors:** semantic identity, scope, cardinality and supported variants; no implicit first-match recovery for required unique controls.
- **Page contracts:** identity, readiness for the next route, and readiness for test interaction; conditionally applicable contracts must remain non-vacuous.
- **Transitions:** source, action, destination, expected effects, deadline and recovery policy. Zero-action arrival needs an observable reason.
- **Behavior oracles:** the actual product claim, such as a saved card persisting after reopening, the submitted fixture becoming the active document, or private mode changing the relevant behavior.
- **Execution boundaries:** fixture ownership, state cleanup, environment restoration, attempt IDs and failure evidence.

A snapshot is useful for diagnostics or a claim explicitly about one captured hierarchy. It should not authorize a later action. A read-only probe should not quietly alter the app through overlay recovery unless that recovery is a declared and recorded part of the setup contract. Fenix's readiness helper currently allows overlay recovery, which is worth preserving explicitly rather than hiding in the word “probe.”

A required wait should fail control flow; a probe should return a result the caller must interpret. Observation polling is different from repeating an action. A bounded retry can be valid setup, but should not be counted as successful first-attempt product behavior.

## Experiments that distinguish failures from plausible hypotheses

These are proposed controlled experiments, not results from this audit. Run each with a deterministic local fixture and preserve every attempt.

| Experiment | Deliberate perturbation | Required verdict or evidence |
| --- | --- | --- |
| Destination oracle mutation | Replace one transition action with a no-op in an isolated test fixture | Navigation must fail before tracked state advances; a pass exposes an absent oracle |
| Already-at-state mutation | Put the UI on a different page while retaining/adopting the old tracked name | Calling navigation to that name must revalidate or fail |
| Fenix fast path | Show identity anchor while withholding ready content | Default destination navigation must not succeed until its requested profile holds |
| Delayed document | Delay a unique local page's content; show an old page with similar controls | URL helper must verify the new token, not just toolbar presence or indicator absence |
| Never-ending load | Keep the progress indicator present beyond the deadline | Required load wait must fail explicitly |
| Dynamic list identity | Insert/reorder rows between enumeration and action | Record selected item ID and actual outcome; positional retargeting must be detected |
| Duplicate locator | Place two matching controls in different verified containers | Required unique locator must reject ambiguity |
| Dropped first tap | Ignore one tap, then accept the next | One-tap behavior test fails; recovery-enabled setup records the extra attempt |
| Persistent form | Keep Save form open without raising an XCTest action error | Save-and-close helper must fail at its own boundary |
| Empty accessibility collection | Supply no inspected elements, then a known unlabeled element | No universal-success claim for empty coverage; known violation must affect verdict |
| Dirty worker | Seed WebKit data/preferences, run B alone and A→B/B→A | Boundary probes identify leftovers; results should not depend on prior tests within the declared contract |
| Async clear | Delay cleanup completion | Test readiness must remain blocked until cleanup is acknowledged |
| Snapshot timing | Vary snapshot workload independently of menu transition latency | Identify whether reported metric follows harness work or the actual transition |
| Graph lifetime | Repeatedly construct/release graphs with weak sentinels | Demonstrate retained nodes and measure growth separately from UI state contamination |
| Graph visitor | Use a two-node synthetic route and collect visit names | Exactly the arrived node is reported at each successful checkpoint |

Do not use a single successful rerun as validation. Report first-attempt failures, recovered action counts, retry outcomes, incorrect-pass rate under mutations, and oracle detection rate. For timing experiments, keep device/runtime/build settings fixed and record observation overhead separately. Functional simulator tests can establish contracts; they do not establish physical-device performance.

The smoke plan currently contains `testRepetitionMode: retryOnFailure`. That configuration is not evidence that CI discards failures, but audit runs should disable test retries and retain `.xcresult` attempts to avoid confusing eventual success with first-attempt reliability. Compare the reporting pipeline separately before alleging retry masking. [Smoketest.xctestplan:15](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/Smoketest.xctestplan:15)

## Remediation order

1. Fix discarded required waits, assert Save closure, and make accessibility verdicts honest. These changes directly close silent success paths.
2. Repair URL action chaining and introduce URL/content-specific completion checks.
3. Add mandatory identity/readiness checks to a small navigation slice: home → menu → settings and browser → tab tray. Verify each edge before committing state.
4. Replace manual state adoption in that slice with verified adoption. Add negative contract tests before migrating more nodes.
5. Establish a verified cleanup boundary, including completion acknowledgement for asynchronous WebKit cleanup. Record exclusions rather than claiming a universal reset.
6. Separate performance measurement from navigation setup and snapshot overhead.
7. Add graph structural/lifetime tests, explicit route variants, and truthful visitor events.
8. Expand only after mutation tests show that the new oracles reject incorrect behavior. Port Fenix's principles while correcting its identified gaps.

The acceptance criterion is not simply fewer red runs. It is that a test fails when the intended transition, interaction, behavior or isolation boundary is deliberately broken, and that the evidence identifies which contract failed.
