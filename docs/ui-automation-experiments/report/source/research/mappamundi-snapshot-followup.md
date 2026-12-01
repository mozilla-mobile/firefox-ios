# Snapshot follow-up: historical evidence, false passes, and race candidates

The earlier finding that MappaMundi contains no explicit `snapshot()` call was too narrow to answer whether snapshots are involved underneath the harness. **Snapshots are explicitly used by current Firefox iOS helpers and tests, and XCTest itself has snapshot-based query machinery.** That is different from proving MappaMundi retains and later reuses a stale hierarchy. I have not established the latter.

The subsequent [XCTest and XCUIAutomation deep dive](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/xctest-builtins-technical-audit.md) examines the underlying Apple API contracts and includes executed expectation probes, the performance metrics' process-selection defect, and a screenshot-conversion false-pass path.

This follow-up uses Firefox iOS `a74221b132a95111c85322ae63a420a57303beda` and resolved MappaMundi `f56a6e483163a761adc8cd25c337db0ed1eac524`, plus the identified historical commits. The counterexamples below are derived from complete test/helper control flow. They are not claims that fault injection has been run or that the described failure happened in CI. No source or scheme changes were made, and no new UI tests were run. The existing November 30 result bundle was inspected read-only; its three passing Bookmarks tests do not exercise or validate the counterexamples below.

## What was verified about snapshots

### Current helper captures and traverses a tree

`PhotonActionSheetScreen.readHeaderCaption` first tries a tagged caption. Its fallback explicitly does this:

```swift
guard header.exists, let snapshot = try? header.snapshot() else { return nil }
let captions = labelledLeaves(of: snapshot)
return captions.count > index ? captions[index] : nil
```

`labelledLeaves` recursively traverses `XCUIElementSnapshot.children`, selects nonempty labels on `.other` leaves, and identifies the document name/type by ordinal position. This is a captured-element-tree assertion strategy, not just a similarly named screenshot helper. See [PhotonActionSheetScreen.swift:120](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/PhotonActionSheetScreen.swift:120) and [PhotonActionSheetScreen.swift:130](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/PhotonActionSheetScreen.swift:130).

There is an important limit to the criticism: `waitForHeaderCaption` invokes that reader again on every poll. It does not retain one tree across navigation. It retains the last non-nil caption string, but an expected string causes immediate return and a wrong final string fails the caller's assertion. That code does not support claiming a wrong cached caption automatically passes. See [PhotonActionSheetScreen.swift:99](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/PhotonActionSheetScreen.swift:99).

The remaining risks are specific: ordinal leaves can change meaning; `exists`, label reads, fallback capture, later assertions and actions happen at different times; an expected placeholder is explicitly accepted after stripping the extension; and matching the offered filename does not establish the bytes of the eventual saved document. Those require semantic identity and outcome checks, not a blanket prohibition on snapshots. See [PhotonActionSheetScreen.swift:63](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/PhotonActionSheetScreen.swift:63).

### Historical evidence matches the reported area of concern

Commit [`afaea52a55e928e3881ca4c4059346fc842ac6d7`, September 12, 2023](https://github.com/mozilla-mobile/firefox-ios/commit/afaea52a55e928e3881ca4c4059346fc842ac6d7), “Optimize performance tests to fix timeouts,” includes the commit-message phrase “use local snapshot for element assertions.” The diff introduces:

- Explicit `.snapshot()` calls and local child filtering in `DatabaseFixtureTest` and `PerformanceTests`.
- An existence-polling helper in `BaseTestCase`.
- A change from waiting for the fixture's expected row count to waiting only for table existence before capturing and asserting.

The last change is a substantive readiness weakening. The old bookmark fixture waited for `count == 1001`; the replacement waited for the table to exist, captured its children, dropped the then-present special row, and asserted 1000. The count convention has since changed, but the current fixture still captures once after table existence. See [DatabaseFixtureTest.swift:38](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/DatabaseFixtureTest.swift:38). This is solid historical evidence of the snapshot optimization and its contract change; it does not identify every helper the user may remember or establish that the optimization caused a measured flake rate.

Another historical change, [`4038bf01f11e74ac26dfcb196eb29674d07633b1`, August 12, 2025](https://github.com/mozilla-mobile/firefox-ios/commit/4038bf01f11e74ac26dfcb196eb29674d07633b1), comments out the website-filter result assertion while noting that `localhost` remains in `debugDescription` despite not being visible. This is evidence of hierarchy-versus-visibility confusion and a lost oracle. It is not evidence of a persistent cached tree.

### Underlying XCTest execution is a separate layer

Apple's own WWDC17 slides describe queries evaluated using accessibility snapshots, then optimizations involving remote query evaluation, reduced snapshots, and first-match execution that can eliminate snapshots. Thus, searching MappaMundi for `.snapshot()` cannot rule out snapshots underneath its XCTest calls. Those historical implementation slides also do not justify asserting that every modern query takes a complete snapshot, that every property read is a new capture, or that a particular cache lifetime is guaranteed. [Apple's query architecture, PDF pages 102–144](https://devstreaming-cdn.apple.com/videos/wwdc/2017/409cjm7echviyzl/409/409_whats_new_in_testing.pdf?dl=1).

Apple documents the explicit snapshot API as capturing element attributes and descendant hierarchy. It separately states that `debugDescription` may include the descendant tree and that depending on its data in a test is unsupported. It is appropriate as failure diagnostics, not as a supported visibility or semantic-state oracle. [Snapshot API](https://developer.apple.com/documentation/xcuiautomation/xcuielementsnapshotproviding), [debugDescription contract](https://developer.apple.com/documentation/xcuiautomation/xcuielement/debugdescription).

The current `SettingScreen` helper even comments that each frame comes from its own snapshot. That records the harness author's rationale; the code proves separate frame observations, not the exact internals of their capture. Likewise, the focus helper describes reading keyboard focus through KVC on an accessibility snapshot. See [SettingScreen.swift:408](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/SettingScreen.swift:408) and [XCUIElementHelpers.swift:201](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:201).

No explicit snapshot capture, `allElementsBound…` enumeration, or `debugDescription` use was found in the resolved MappaMundi `Sources/`. A retained query handle is not itself an immutable `XCUIElementSnapshot`. The stale-snapshot hypothesis would need observation timestamps, document/element identity and action-resolution evidence; the source findings already establish several weaker contracts independently of that hypothesis.

## Concrete tests and counterexamples

### 1. Filtering can be broken without failing the filter test

**Test:** `DataManagementTests.testFilterWebsiteData`, [DataManagementTests.swift:87](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/DataManagementTests.swift:87). **Classification:** missing behavior oracle; high-confidence false-pass path.

The test creates website data, types `mozilla`, waits for the `Search results` table, then cancels filtering. Its filtered-row count assertion is commented out at lines 109–110. The remaining count check runs after cancellation and examines images or static texts in the restored list.

**Counterexample:** make filtering a no-op while preserving the search table and cancel behavior. All entries remain during the filter, yet the table-existence check and final unfiltered count can pass. Returning no matches can also evade the filtering assertion if the table still exists and cancellation restores the data.

**Required repair:** prove the seeded domain records exist first; while the query is active, assert the expected domain identities are included and the nonmatching identities excluded. Check filtering and cancellation as separate outcomes. Navigation readiness cannot supply this missing business assertion.

### 2. “Keeps both copies” can accept replacement

**Test:** `ShareToolbarTests.testSavePdfToFilesOffersTheDocumentAndKeepsBothCopies`, [ShareToolbarTests.swift:189](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/ShareToolbarTests.swift:189). **Classification:** contradictory recovery behavior plus missing persistence oracle; high-confidence conditional false-pass path.

The test saves the same document twice. Its save helper verifies the prefilled name, picker dismissal, toolbar visibility and address, but never enumerates or reopens the two destination files. See [ShareToolbarTests.swift:286](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/ShareToolbarTests.swift:286). The duplicate-name handler accepts the first existing button in `["Keep Both", "Replace"]`. See [DocumentPickerScreen.swift:128](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/DocumentPickerScreen.swift:128).

**Counterexample:** the duplicate alert offers only `Replace`; the helper chooses it, overwrites the original, and returns to the PDF. Every remaining assertion can pass with only one saved copy. Even without that branch, successful dismissal does not prove two persisted artifacts or correct contents.

**Required repair:** control the destination and initial contents; require the keep-both outcome rather than falling back to replacement; verify two distinct persisted files and their content. UI metadata assertions remain useful, but should be reported as metadata coverage.

### 3. Accessibility label violations do not fail the label test

**Test:** `A11ySettingsTests.testSettingsMainMenuAccessibilityLabels`, [A11ySettingsTests.swift:26](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11ySettingsTests.swift:26). **Classification:** report-only success; potentially vacuous coverage.

The test collects missing labels and attaches a report. Neither the test nor `generateAndAttachReport` fails for a nonempty violations list. The collector also excludes unlabeled elements with empty identifiers, skips elements found absent after attribute reads, and accepts empty collections. See [A11yUtils.swift:21](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11yUtils.swift:21) and [A11yUtils.swift:101](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11yUtils.swift:101).

**Counterexample:** remove an eligible button's label while leaving navigation usable. The report can contain the violation and the test still pass. If no relevant elements are collected, an empty report produces an all-elements-labeled message without a nonempty coverage check. Missing identifiers can also exclude the very elements requiring attention.

**Required repair:** verify the expected destination and required population, enforce zero unexpected violations, and report examined/skipped counts. Some neighboring tests use `performAccessibilityAudit` and do record failures; this finding concerns the custom label-report path, not every accessibility test. Separately, `testSettingsMenuPageAudit` returns normally for unsupported configurations instead of throwing `XCTSkip`, allowing zero audit work to appear passed. See [A11ySettingsTests.swift:8](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11ySettingsTests.swift:8).

### 4. General-section membership is inferred from a loose, nonstable geometry check

**Test:** `AIControlsTests.testPageSummariesSettingsSections`, [AIControlsTests.swift:156](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/AIControlsTests.swift:156). **Classification:** weak oracle plus race candidate.

`assertSummarizeSettingsIsInGeneralSection` reaches a predicate that checks `cell.isBelow(header)`. That helper separately reads the two frames for ordering and again for distance, accepting a distance under 700 points. The wait finishes on its first successful evaluation. It neither proves the cell is before the next section header nor requires sustained stable geometry. See [SettingScreen.swift:401](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/SettingScreen.swift:401) and [XCUIElementHelpers.swift:65](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/XCUIElementHelpers.swift:65).

**Counterexample:** move the row into another section that remains within 700 points below General; the predicate still succeeds. During a relayout, separately sampled frames can also yield a transient passing relation. The subsequent language and toggle checks prove contents of the opened settings page; they do not prove the row belonged to General.

**Required repair:** prefer an explicit semantic section identifier/association. If geometry is unavoidable, include both section boundaries from a coherent observation and define an appropriate stability condition. A fresh capture can improve internal consistency; freshness alone does not prove eventual state.

### 5. Sharing can race document readiness despite a “page loaded” helper

**Test:** `ShareToolbarTests.testSharingPdfRepeatedlyAndAcrossDocumentsNeverOffersAStaleFile`, [ShareToolbarTests.swift:207](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/ShareToolbarTests.swift:207). **Classification:** concrete missing synchronization guarantee; potential intermittent failure and incomplete content proof.

After sharing the first PDF, the test calls `nowAt(BrowserTab)`, `openURL(secondUrl)`, `waitUntilPageLoad()`, then taps Share. `nowAt` only changes the model. `openURL` runs `LoadURLByTyping`; that action does not chain the separately registered `LoadURL → WebPageLoading` transition. The loading node's wait is commented out anyway. `waitUntilPageLoad` can return without observing a spinner or after its disappearance wait times out because both waits are optional and the second result is discarded. See [MMNavigator.swift:257](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:257), [FxScreenGraph.swift:315](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/FxScreenGraph.swift:315), [registerUrlBarNavigation.swift:34](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerUrlBarNavigation.swift:34), [registerCommonNavigation.swift:10](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/registerCommonNavigation.swift:10), [BaseTestCase.swift:488](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/BaseTestCase.swift:488).

**Possible schedule:** submission begins; the loading indicator is delayed or unobserved; the optional wait expires; Share remains actionable; the test opens the share sheet while the resource or share-item provider is still transitioning. XCTest's general idleness handling is not an explicit assertion of the expected document's readiness.

**Important counterevidence:** this test does check the second document's name, PDF type and prefilled picker filename. A permanently stale first-document name should fail those checks. It would be inaccurate to call the test assertion-free or claim any stale document passes. The narrower remaining false-pass possibility is correct metadata paired with stale/incorrect bytes: the test never opens or hashes the saved file. Filename/type reads also occur separately and do not establish one stable share payload.

**Required repair:** require the expected navigation/document identity and a ready share payload before tapping; verify the saved document's distinctive contents. Record the identity at submission, readiness, share creation and persisted output to distinguish a stale observation from a real stale app payload.

### 6. Fixture assertions can race population and accept the wrong records

**Tests:** `DatabaseFixtureTest.testBookmarksDatabaseFixture` and `testHistoryDatabaseFixture`, [DatabaseFixtureTest.swift:38](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/DatabaseFixtureTest.swift:38), [DatabaseFixtureTest.swift:58](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/DatabaseFixtureTest.swift:58). **Classification:** readiness race and count-only oracle.

Both wait for table existence and take one snapshot. Bookmarks counts `.cell` children; History counts all children, with OS-specific totals that include structural elements.

**Counterexamples:** a table appears before all fixture rows arrive, producing a false failure; or the wrong records occupy the expected number of rows, producing a false pass for fixture-content correctness. A wrong record count can also be concealed by a different count of non-record children in the History assertion. These do not require a stale cached tree: a perfectly current capture can still be too early or assert the wrong property.

**Required repair:** establish fixture ingestion/completion and expected record identities separately from container existence; count record rows, not all hierarchy children; poll the intended invariant if rendering is asynchronous. The historical change above explains exactly where a stronger count barrier was removed.

### 7. The history-opening metric can omit history opening

**Test:** `PerformanceTests.testPerfHistory1openMenu`, [PerformanceTests.swift:161](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PerformanceTests.swift:161). **Classification:** measurement does not cover the named operation.

Navigation to History and table-existence waiting happen before `measure`. The measured closure captures a snapshot, filters children and asserts a count.

**Counterexample:** make opening History much slower while leaving the populated hierarchy equally fast to inspect. The measured duration can remain essentially unchanged. Snapshot/query cost is measured; the opening operation is outside the interval. Conversely, changes in accessibility-tree cost can move the metric without changing the user-visible transition.

**Required repair:** put the transition and a defined, observed destination-ready boundary inside the interval, reset the starting state per sample, and state whether the measure includes test-driver overhead. This is a misleading measurement even when every functional assertion is correct.

## What this means for MappaMundi and the Fenix comparison

Responsibility needs to remain explicit. Optional destination checks and unverified `nowAt` belong to MappaMundi's navigation contract. The disabled/ignored loading waits belong to Firefox's integration. Missing filter, accessibility and file-persistence oracles belong to the tests/helpers. Snapshot count assertions and positional leaf matching are harness strategies. Replacing the graph library alone would not correct all of these.

The useful Fenix pattern is to execute an edge, verify a checkpoint, and only then commit observed arrival; require a nonempty applicable readiness contract; and collect state-probe evidence alongside UI observations. See [BasePage.kt:230](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/BasePage.kt:230), [PageReadiness.kt:95](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/PageReadiness.kt:95), [StateProbe.kt:412](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/StateProbe.kt:412). But page arrival is not equivalent to successful filtering, two saved files, or correct document bytes. Those need independent behavior oracles in either harness. The original audit also identifies Fenix's identification-only fast path and sequential, non-atomic readiness reads.

The first adversarial checks should be narrowly targeted: disable filtering; remove an eligible label; offer only Replace; relocate the settings row; delay second-document readiness; substitute wrong fixture identities while preserving counts; and delay History opening without changing its final hierarchy. Each proposed experiment has a specific assertion or metric that should react. Run those as controlled mutations separately from ordinary repeat runs: repeated green tests alone cannot demonstrate that an oracle would detect a regression.
