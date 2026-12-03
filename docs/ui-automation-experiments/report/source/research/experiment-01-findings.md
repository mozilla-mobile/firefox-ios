# Experiment 1: does Fennec navigation verify arrival?

**Result: the concern is confirmed for the tested transition under controlled fault injection.** MappaMundi returned normally and reported `BrowserTabMenu` when the menu-opening action did nothing. The app remained on its home screen. An independent UI arrival assertion caught the mismatch in both injected cases.

The normal control passed. The experiment ran three cases once each: **1 passed, 2 failed at the intended arrival assertion, 0 skipped, 0 expected failures**. Xcode returned exit code 65 and retained both failures. This is a successful reproduction of the missing contract, not evidence of three ordinary product-test outcomes.

## Question and method

Does successful return from `navigator.goto(BrowserTabMenu)`, together with `navigator.screenState == BrowserTabMenu`, establish that Fennec actually opened its main menu?

A new `NavigationArrivalExperimentTests` class used the existing `BaseTestCase`, primary `createScreenGraph` registration, and MappaMundi dependency. It exercised the direct `NewTabScreen → BrowserTabMenu` edge. It did not use `ScreenGraphTest`'s separate demonstration graph.

Before navigation, every case required the real homepage collection and menu button to exist, required that button to be hittable, and asserted that two menu-specific markers were absent. Only then did the probe adopt `NewTabScreen` as its initial model state. This avoids using an unverified initial model assignment to manufacture the result.

The control retained the original `screenState.tap(...)` edge. The fault variants replaced only that edge's gesture with a closure that increments a counter and returns without tapping. The graph topology, destination registration, and app implementation remained unchanged. Each fault case verified that the closure executed exactly once; the control verified zero suppressions.

After `goto` returned, the probe recorded the model destination and independently queried the Settings cell and Bookmarks button using native XCTest queries. It then allowed up to five seconds for both markers to exist. It saved JSON evidence and a screenshot before asserting actual arrival. There was no `XCTExpectFailure`, exception swallowing, test retry, or corrective interaction in this probe.

## Measurements

| Case | Suppressed actions | Model after `goto` | Settings / Bookmarks immediately after return | Markers after observation window | Final test verdict |
| --- | ---: | --- | --- | --- | --- |
| Normal control | 0 | `BrowserTabMenu` | Present / present | Present / present | Passed |
| Suppressed tap, case 1 | 1 | `BrowserTabMenu` | Absent / absent | Absent / absent | Failed: arrival contract |
| Suppressed tap, case 2 | 1 | `BrowserTabMenu` | Absent / absent | Absent / absent | Failed: arrival contract |

| Case | Elapsed inside `goto` | Independent arrival-wait elapsed | Whole test duration |
| --- | ---: | ---: | ---: |
| Normal control | 1,579.096 ms | 1,106.718 ms; completed | 24.080 s |
| Suppressed tap, case 1 | 0.033 ms | 5,032.178 ms; timed out | 16.518 s |
| Suppressed tap, case 2 | 0.061 ms | 5,029.769 ms; timed out | 15.962 s |

The `goto` durations use monotonic runner-clock readings around that call. They are diagnostic observations, **not performance benchmarks or measurements of IPC alone**. The independent wait begins after the initial post-return queries. Its measured duration includes polling overhead, so it can slightly exceed its configured timeout. The control's wait duration is not its menu-opening latency: the menu markers were already present before that wait began.

In both injected cases, the homepage remained in the hierarchy and its menu button remained hittable. In the control, the homepage also remained in the hierarchy behind the menu, but the underlying menu button was no longer hittable. **Homepage existence alone would therefore have been an inadequate discriminator.** The two destination markers and screenshots provide the relevant distinction.

The model-state assertion passed in all three cases. The only reported test failures were the final independent assertion:

> ARRIVAL_CONTRACT_VIOLATION: goto returned and model claims menu, but independent menu markers are absent

## Visual evidence

I inspected all three after-navigation screenshots. The control visibly presents the main menu with Bookmarks and Settings. Both fault cases visibly remain on the homepage with the toolbar available and no menu presented.

- [Control: menu presented](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/testControlMenuArrival-after.png)
- [Suppressed case 1: homepage remains](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/testSuppressedMenuTapFirstAttempt-after.png)
- [Suppressed case 2: homepage remains](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/testSuppressedMenuTapSecondAttempt-after.png)

## Interpretation and risk decision

**Established:** this navigation path accepts an action that returns normally without achieving its destination. MappaMundi advances the model and returns without requiring an observed menu. A model-only arrival assertion accepts the wrong application state; the added UI oracle rejects it.

This upgrades finding F1 from source-backed analysis to a runtime-confirmed contract gap on this edge. Its **High assurance-risk** classification remains appropriate. It does not need promotion to Critical: that would require evidence about reliance on this result for a consequential decision, which this experiment did not examine.

**Not established:** that native XCTest taps naturally fail silently; that an existing end-to-end test falsely passes in CI; a frequency of real-world failures; redraw timing; stale snapshot reuse; or any Apple API defect. The injected closure deliberately bypasses the native tap. A real XCTest action may independently detect a targeting problem and fail before MappaMundi advances. This experiment tests the graph's handling of a normally returning action with no intended effect.

The two red cases are the new diagnostic tests doing their job. They do not show XCTest turning a recorded failure green. Conversely, their failures do not vindicate the original navigation contract: the added independent assertion is precisely the check that detected the mismatch.

**Recommended change:** require an observed destination contract for this edge and, ultimately, all supported navigation entry paths; commit tracked arrival only after that contract succeeds. This evidence supports targeted hardening, not an immediate wholesale MappaMundi replacement. Neither adding action retries nor increasing arbitrary sleeps supplies the missing assertion.

## Execution integrity and limitations

- Xcode 27.1, build 27A9275; arm64 iPhone 18 Pro simulator running iOS 27.0, build 24A434.
- Firefox iOS commit `a74221b132a95111c85322ae63a420a57303beda`; MappaMundi `f56a6e483163a761adc8cd25c337db0ed1eac524`.
- Execution occurred on 30 November 2026, approximately 16:52–16:53 America/Chicago. The reported test session elapsed about 90.9 seconds, excluding the isolated build.
- Only the new experiment class was selected. No database-fixture tests, performance tests, section-placement experiment, or redraw experiment ran. The existing app build includes its usual resources; this probe did not load a database fixture.
- Each case launched the app through the normal base setup with profile-clearing arguments. This describes the setup used, not a claim of complete simulator hermeticity.
- The log reports runner restarts after failed cases and ends one restarted process with a zero-test summary. The authoritative result bundle nevertheless records all three cases, one run each, and retains both assertion failures. Those restarts are not counted as retries or successful repetitions. Their cause was not established here.
- The log also contains SDK/debugger metadata messages and a URLSession upload warning. Neither the summary nor per-case details attributes a test failure to those messages. They remain preserved in the raw log.
- This is a bounded fault-injection result: one control and two fault cases, on one device/runtime. It is not a reliability-rate estimate.

## Reproducibility and artifacts

The experiment lives in an isolated detached worktree. SHA-256 checks verified that the original test sources and your pre-existing Fennec scheme remained unchanged. No production fix was applied. The isolated checkout and build products are retained for reproduction.

- [Exact experiment patch](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/experiment.patch)
- [Reproduction script](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/reproduce.sh): requires the retained local checkout/build environment and a new output-directory argument. Exit code 65 is expected while the two diagnostic cases expose the gap.
- [Structured measurements](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/measurements.json)
- [XCTest summary](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/summary.json) and [per-case results](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/tests.json)
- [Full Xcode result bundle](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/results.xcresult)
- [Execution log](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/run.log), [compressed build log](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/build.log.gz), and [provenance and unchanged-source checks](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/provenance.json)
- [Attachment manifest](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/navigation-arrival-experiment/attachments/manifest.json): original screenshots, JSON attachments, and the two failure recordings. Per-case activity and detail JSON files are saved alongside this report.

**Stopped after experiment 1 for review.** No subsequent experiment has started.
