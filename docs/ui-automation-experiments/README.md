# UI automation experiment record

This WIP branch (`jackiej/MTE-6627-mappamundi-audit`) preserves the six experiment parts and the audit for [MTE-6627](https://mozilla-hub.atlassian.net/browse/MTE-6627). It contains diagnostic instrumentation and deliberately failing challenge tests, not production fixes. The original application checkout is unchanged by the experiments.

## Start here

Open [the decision brief](report/index.html), then follow links to the [technical review](report/technical-review.html) or individual experiment pages. Keep the report directory together for offline navigation. The committed report includes compact evidence, source excerpts, screenshots and builders. Full xcresult/log/video ZIP archives and `report-source.zip` are separate handoff artifacts; their download links require those archives alongside the HTML.

After bootstrapping this branch with the repository instructions, select one experiment runner. For example, from the repository root:

```sh
bash docs/ui-automation-experiments/reproduce-e05.sh \
  "$PWD" SIMULATOR_UDID /path/to/new-results
python3 docs/ui-automation-experiments/collect-e05-results.py /path/to/new-results
```

Runners are provided for E01, E02a, E02b, E03, E04 and E05. They explicitly select the functional test plan and relevant cases. Do not apply the preserved patches to this branch: the combined experiment code is already present. Challenge assertions intentionally fail in several experiments, so judge reproduction by case identity, evidence and failure location rather than a green whole-suite run. Probe flags are enabled by the relevant test classes; normal runs do not enable the diagnostic endpoints.

The branch also includes a post-run lint cleanup (license headers, formatting, and an unchanged assertion message split across two string literals). Frozen patches and excerpts retain the exact recorded source; the docs evidence directory is excluded from SwiftLint because it is not compiled. Simulator experiments were not rerun for this cleanup.

The recorded runs predate this packaging commit. Creating this branch does not constitute another simulator run. See each experiment's provenance and limitations, including the separately documented E01 comment-only annotation.

## Recorded experiment E01

**Question:** does navigation report menu arrival when the registered menu gesture has no effect?

One ordinary control passed. Two independently launched challenge cases suppressed exactly one menu tap and failed the newly added independent arrival assertion. In all three cases the graph reported the menu destination. The challenge failures are the diagnostic result; they are not converted into expected failures or retried until green. A build error, a simulator error, or an unrelated assertion failure is not reproduction.

The tested sources are `firefox-ios/firefox-ios-tests/Tests/XCUITests/BookmarksTests.swift` (appended `NavigationArrivalExperimentTests`) and `registerToolbarNavigation.swift` (one disabled-by-default fault seam). The control uses the original menu tap. No product code was changed. Class comments explain the purpose, deliberate fault, source validation, independent oracle, evidence capture, and timing limits.

The original patch, provenance, measurements, logs, screenshots, videos, and xcresult bundle remain in `navigation-arrival-experiment` in the evidence bundle. The added comments preserve every non-comment source line. `experiment-01-commented.patch` is the annotated source version; it has not been rerun. The original executed patch is retained unchanged, with a separate hash. Apply one patch, not both.

## Local reproduction

Start with a bootstrapped monorepo at `a74221b132a95111c85322ae63a420a57303beda`, Xcode 27.1 (recorded build 27A9275), and a compatible installed simulator. Follow the repository build instructions for dependencies and generated assets. The recorded simulator was iPhone 18 Pro, iOS 27.0 (24A434). MappaMundi was `f56a6e483163a761adc8cd25c337db0ed1eac524`.

If the WIP checkout already contains the experiment sources, do not apply the patch again. Otherwise, from a clean checkout at that base:

```sh
git apply --check /path/to/experiment-sharing/experiment-01-commented.patch
git apply /path/to/experiment-sharing/experiment-01-commented.patch
bash /path/to/experiment-sharing/reproduce-e01.sh \
  /path/to/firefox-ios SIMULATOR_UDID /path/to/new-results
```

The output directory must not exist. Find simulator identifiers using `xcrun simctl list devices available`. The script selects only `NavigationArrivalExperimentTests`, uses the explicit functional test plan, and disables parallel testing. There is no whole-test retry loop. `EXPERIMENT_SOURCE_PACKAGES` optionally supplies an already resolved SourcePackages directory; `EXPERIMENT_DERIVED_DATA` optionally supplies a build cache. Neither is required. Check the package revision and test plan when comparing another checkout.

The portable runner is shell-syntax checked, but has not been exercised on a second machine. The original `navigation-arrival-experiment/reproduce.sh` preserves the recorded machine-specific commands. The original scheme's local change only selected Smoketest as the default; the experiment explicitly selects FullFunctionalTestPlan, so that personal scheme change is excluded from the experiment patch. Local dependency symlinks and build outputs are also excluded.

## E02 design (now completed; see results below)

Both parts have now completed. The original design below is retained; recorded outcomes follow. Its two parts have separate owners and conclusions:

1. **E02a — MappaMundi state helpers and their Fennec registrations.** Exercise `toggleOn`, `toggleOff`, and `synchronizeWithUserState`, comparing requested mode, modeled mode, and independently observed mode. Include valid regular/private controls, repeated selection, and the existing private-selector `toggleOff` call. A separate explicitly injected wrong model flag tests the trust boundary. `synchronizeWithUserState` only updates graph routes; lack of app synchronization is not itself a violation of its implementation contract.
2. **E02b — actual feature configuration.** Exercise `FeatureFlaggedTestBase.addLaunchArgument` through `UITestAppDelegate.loadExperiment`, with valid enabled/disabled inputs and a missing-file challenge. Observe the effective flag plus feature-specific UI behavior. Establish a baseline opposite the requested challenge value so defaults cannot make ignored configuration appear correct. If the controls cannot distinguish the feature on this simulator, stop with an inconclusive result. Missing-file setup acceptance alone is weaker evidence than a test falsely passing under the wrong feature state.

The MappaMundi package supplies state/routing/action callbacks. Fennec supplies these feature launch helpers. The experiment must attribute any defect to the layer responsible. No database fixtures or performance tests are part of E02. The observation/action and natural-update experiments are recorded as E03 and E05 below.

## Sharing and HTML report

`experiment-register.json` records stable experiment IDs, status, source ownership, controls, oracles, conclusions, and limits. Paths in that register refer to the evidence bundle layout: sibling `experiment-sharing/` and `navigation-arrival-experiment/` directories. Its copy in the source checkout is a record of that layout, not a claim that all large artifacts are committed there.

`artifact-manifest.json` inventories the original E01 evidence with sizes and SHA-256 hashes. Preserve original run artifacts; later reruns receive new directories and records. Hashes identify the preserved files; they are not proof of experimental validity.

The HTML report has a concise decision brief, a full technical review, and six experiment pages covering hypotheses, controls, results, limitations and reproduction. Report links are portable. The WIP source tree retains compact evidence and scripts; full evidence archives remain separate. Original logs and provenance retain local machine paths.


## E02a completed

Apply `experiment-02a.patch` to the pinned, bootstrapped iOS checkout (independent of the E01 patch). Run `bash reproduce-e02a.sh REPOSITORY SIMULATOR_UDID NEW_OUTPUT_DIRECTORY`. The validated run selected five cases: correct mode control and unchanged existing test passed; the three added contract assertions failed. See `report/experiment-e02a.html`. The initial oracle-calibration run is preserved separately; these are not statistical flake-rate samples.


## E02b completed

Apply `experiment-02b.patch` to the pinned bootstrapped checkout; run `bash reproduce-e02b.sh REPOSITORY SIMULATOR_UDID NEW_OUTPUT_DIRECTORY`. The corrected three-case run passed both valid on/off controls and failed only the added missing-disabled configuration assertion. Missing input loaded no feature data; effective values and UI remained enabled. This belongs to Fennec launch/app helpers, not MappaMundi package feature injection. The incomplete v1 and oracle-calibration v2 attempts are retained. Read the separate E02b HTML page for five exposed source callsites, limits, screenshots, and exact code. These attempts are not statistical flake-rate samples. E03 is now recorded separately; E04 is recorded below.


## E03 completed

Apply `experiment-03.patch` to the pinned bootstrapped checkout and run `bash reproduce-e03.sh REPOSITORY SIMULATOR_UDID NEW_OUTPUT_DIRECTORY`, then `python3 collect-e03-results.py NEW_OUTPUT_DIRECTORY`. The standalone E03 patch excludes E01/E02 code; use a clean checkout or the existing combined WIP checkout without reapplying it. Five cases ran once: four passed and the captured-coordinate challenge failed the added recipient/destination assertion. The existing named MappaMundi edge reached the new Bookmarks control after replacement; the old coordinates hit History. The burst ended about 1.219 seconds before its recipient, and the natural control had no replacement in the observed gap. This does not confirm a private XCTest cache defect or natural rapid redraws. Three build-only setup failures are preserved. Review `report/experiment-e03.html` for its bounded conclusions.


## E04 completed

Apply `experiment-04.patch` to a clean pinned checkout (it includes the reused E02b probe), then run `bash reproduce-e04.sh REPOSITORY SIMULATOR_UDID NEW_OUTPUT_DIRECTORY` and `python3 collect-e04-results.py NEW_OUTPUT_DIRECTORY`. Do not reapply to the combined WIP checkout. One build and one runtime run: two passing controls, one intentional body failure, and one added configuration-replay failure. All four actual teardowns stopped the app; fresh A/B/A feature/UI requests succeeded. The final same-instance challenge restored an older enabled request after setup replay. No matching conflicting existing caller was demonstrated. See the separate E04 HTML page for exact scope and Fenix comparison.


## E05 completed

Apply `experiment-05.patch` to a clean pinned checkout, or use the already combined WIP checkout without reapplying. Run `bash reproduce-e05.sh REPOSITORY SIMULATOR_UDID NEW_OUTPUT_DIRECTORY`, then `python3 collect-e05-results.py NEW_OUTPUT_DIRECTORY`. All four cases passed twelve natural edit/cancel cycles. Three traced launches each produced seven startup applies (up to five outstanding), thirteen overall, and ten with matching section/item identifiers. No wrong action, sampled address-field replacement, or same-identifier overlap candidate was observed. Exact counts may change with startup content/configuration; preserve actual traces instead of treating these counts as a required reproduction oracle. No reload injection, retry loop, database-fixture or performance tests were used. Read E05 limits before interpreting these callbacks as redraws.
