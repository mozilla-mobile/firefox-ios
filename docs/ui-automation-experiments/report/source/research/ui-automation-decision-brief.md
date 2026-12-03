# Firefox UI automation: navigation and harness investment decision brief

**Prepared for Jackie Johnson · 30 November 2026**

## Decisions recommended

| Evaluation | Recommendation | Reason and boundary |
| --- | --- | --- |
| Fennec navigation: MappaMundi and its integration | **GO: strengthen the navigation contract. NO-GO: leave it unchanged while treating navigation success as verified arrival.** | The inspected integration has **high assurance risk**: it can advance its model without proving the destination. Begin with a bounded implementation; a wholesale graph replacement is not yet justified. |
| Fennec test trustworthiness beyond navigation | **GO: a separate, high-priority helper and oracle remediation track.** | Missing result assertions, discarded required waits, ambiguous targets, and invalid measurement paths cannot all be fixed by replacing MappaMundi. Prioritize tests whose green results support consequential decisions. |
| Continued Fenix efficiency investment | **GO: continue the core contract and enforcement work, with measured expansion gates.** | Observed-arrival checkpoints, nonempty readiness contracts, typed failures, and checked isolation address substantive automation defects. Complete their enforcement and coverage before expanding the model or generated volume substantially. |

These are engineering investment decisions, **not a Firefox release veto**. “High risk” describes what a green result can fail to establish on the inspected paths; it is not an estimate of failure frequency, nor a statement that all Fennec tests are unreliable. Efficiency has a stronger normal execution contract, but still has high-consequence gaps of its own.

**My assessment of the architectural decision:** building shared safeguards in efficiency was justified. The code contains concrete improvements that would prevent several identified iOS failure modes. The evidence does not support abandoning that approach. It also does not establish that every planned abstraction is worthwhile, that most UI failures can be eliminated, or that efficiency already has a measured reliability advantage of a particular size.

## Addendum: configuration and lifecycle contracts

The [focused configuration/state comparison](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/configuration-state-lifecycle-comparison.md) separates MappaMundi's conditional routing and state bookkeeping from Fennec's feature injection and lifecycle helpers. Preserve that setup capability, but require evidence that correctness-relevant modes and flags became effective. The review found unverified mode bookkeeping and silent missing-feature-input handling on iOS, and a concrete inverse-restoration defect in the shared Android feature helper used by efficiency. Efficiency's checked isolation is stronger within its declared scope; it does not verify every effective feature flag. The addendum includes a follow-up experiment plan; those experiments have not been run.

## What the risk labels mean

**Trustworthiness** means a pass establishes the property claimed by the test. **Stability** means comparable executions produce consistent results. A test that always passes without checking its outcome is stable but untrustworthy. A test that correctly catches intermittent product instability may be trustworthy despite intermittent failures.

| Priority | Decision meaning |
| --- | --- |
| **High** | A required transition or outcome can be accepted without adequate evidence; observation errors can resemble success; or isolation/measurement defects can materially mislead results. Repair before relying on that particular claim. |
| **Medium** | A demonstrated design weakness creates timing, maintenance, or diagnostic risk, but an incorrect-pass path has not been established for that use. Escalate when its consequence warrants it. |
| **Critical in a specific deployment** | A high-risk gap supplies the sole evidence for a consequential privacy, security, data-integrity, or release decision. Such reliance has not been established here for a particular test. |

Confidence in a missing source-level check can be high while confidence in its production frequency remains unknown. “Stronger” below describes enforced mechanisms, not a measured cross-platform flake-rate ranking.

## Evaluation 1: navigation contracts

| Concern | Fennec / MappaMundi today | Fenix efficiency today | Decision |
| --- | --- | --- | --- |
| Proving arrival before advancing the model | Entry predicates are optional; `nowAt` directly assigns location; initialization does not perform the normal entry check. **High.** | Normal edges verify a destination checkpoint before committing tracked arrival. **Stronger within that path.** | Make observed arrival mandatory for supported destinations and verified adoption paths. |
| Already-present pages and new documents | Model assignment and URL-loading paths can omit completion verification. **High.** | The already-present shortcut uses identity rather than the full destination readiness profile. Browser identity does not establish the requested URL/document. **High residual risk.** | Apply the requested contract to shortcuts too; bind navigation to route arguments and document identity where relevant. |
| Model facts versus app facts | Recorders can write intended state and later routing trusts it. A toggle of a model flag is not independent app evidence. **High when relied on as truth.** | Edge effects still add/remove declared facts; a page checkpoint does not independently prove every fact. **Partial.** | Distinguish planned effects from observed facts and probe facts that influence correctness-sensitive decisions. |
| Target identity during UI change | Broad and positional targets can resolve to an unintended control; coordinate fallback and repeated taps can change the operation being tested. **High on affected paths.** | Central resolution preserves useful constraints, but `firstDisplayed` does not generally reject ambiguity. **Partial.** | Require scoping and explicit cardinality/selection policy appropriate to the operation. Fresh lookup alone is insufficient. |
| Graph integrity | Duplicate names/edges can replace earlier definitions; repeated entry-wait registration replaces the prior condition. **Medium, potentially High.** | Builder checks duplicate route IDs, variants, contradictory facts, endpoints, and required page verifiers. **Stronger structural enforcement.** | Validate declarations early. Keep runtime identity checks: a structurally valid graph may still describe the wrong UI. |
| Failure attribution | Missing checks allow a broken edge to surface later as an unrelated missing element. | Checkpoints and structured evidence improve localization; weak identities and recovery paths can still misattribute failures. | Record edge, target, observed destination, deadline, and recovery history at the failure boundary. |
| Churn and time-of-check/time-of-use races | XCTest synchronization does not make lookup, action delivery, and product completion one transaction. | Repeated readiness observations also do not make remote interactions atomic. | Treat both as observation protocols with limits; retain product instability as evidence. |

The decisive source comparison is MappaMundi’s optional `enter` condition and direct `nowAt` assignment versus efficiency’s checkpoint-before-`arrive` sequence. The latter is a substantive correctness improvement, not additional ceremony. [MMNavigator.swift:325](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:325), [MMNavigator.swift:257](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/MMNavigator.swift:257), [BasePage.kt:272](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/BasePage.kt:272)

The fairness qualification is equally substantive: efficiency’s identity shortcut, modeled edge effects, and first-displayed resolution leave important exceptions. These need remediation before describing the complete navigation interface as uniformly verified. [BasePage.kt:180](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/BasePage.kt:180), [NavigationEdge.kt:39](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/navigation/NavigationEdge.kt:39), [Resolvers.kt:167](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/core/Resolvers.kt:167)

### Change the execution contract before deciding to replace the graph

**Preferred initial option:** retain MappaMundi’s useful route-planning role while introducing a maintained execution layer, adapter, or focused fork that owns verification and state commit. Borrow efficiency’s contracts; do not port the Android implementation mechanically.

The minimum contract should require: an observed source or explicit verified adoption; a deliberate action with meaningful targeting; destination identity plus operation-relevant readiness; observed effects where routing depends on them; and model commit only after those checks succeed. All paths—including initial adoption, `nowAt` replacements, same-page requests, and intermediate edges—must obey it. Missing verifiers must be invalid configuration, not implicit success.

A wrapper that checks only the final destination is an interim measure. It cannot establish every intermediate transition and may act after internal state has already advanced incorrectly. A final page also cannot prove that a required intermediate behavior occurred.

| Implementation choice | Judgment |
| --- | --- |
| Leave existing integration unchanged | **No-go** as the default proof of successful transitions. Continue giving credit to independent test assertions that actually establish outcomes. |
| Add a final-page assertion at selected call sites | Useful immediate containment, with explicitly limited claims. Not the complete remedy. |
| Harden execution around/within MappaMundi | **Preferred pilot.** Preserve routes and test intent while establishing consistent checks and truthful evidence. |
| Replace MappaMundi with a new executor/graph | **Conditional go** if required hooks or state ownership make hardening brittle, or a pilot shows replacement has lower total maintenance cost. Source findings alone do not establish that economics. |

### How app redraw changes this decision

The audit found source and Mozilla history supporting excessive updates and concrete view-replacement paths. It did **not** verify the recalled five-to-nine redraws every three-to-five milliseconds, nor prove that XCTest reused the same stale snapshot for a subsequent tap. Existing action traces show resolution work during the action. Details and timing limits are in the [redraw evaluation](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/ios-redraw-race-evaluation.md).

This strengthens the need to distinguish product instability from harness defects. It does not excuse unverified arrival or missing outcomes. A correct failure caused by UI churn should remain a product signal. A coherent snapshot can be useful for relationships within one observation; it cannot guarantee future actionability. Neither platform supplies stability “for free,” and banning snapshots would remove useful evidence without closing the race.

## Evaluation 2: general helpers and test quality

These concerns need separate ownership from the navigation-library decision.

| Category and consequence | Fennec evidence | Efficiency benefit and remaining limit | Priority |
| --- | --- | --- | --- |
| **Vacuity / missing business outcome:** green without proving the feature | Website-data filter result assertions are commented out. Custom accessibility findings are reported without an enforced zero-violations verdict. | Empty required groups and applicable readiness sets are rejected. Authored history/cookie deletion tests establish meaningful before/after outcomes. This does not automatically give every test a sufficient oracle. | **High** |
| **Required operation fails but helper returns normally** | Form-closure and other waiting results can be discarded. | Required core verbs distinguish lookup error, absence, wrong state, unsupported resolution, and action failure, then throw. Low-level Boolean probes and optional verbs still require correct use. | **High** |
| **Wrong target / weak identity** | First-table, broad, and positional selection can interact with unrelated UI. | Central resolution reduces inconsistent backend handling, but first-displayed selection and device-wide text lookup remain insufficient for some claims. | **High where false acceptance is possible** |
| **Retry changes what “pass” means** | Repeated taps or forced coordinates can conceal a failed first interaction or act on different UI. | Whole-test in-process retry is removed from inspected `BaseTest`; browser helpers still reload/reclick. Setup recovery must be distinguished from proving first-action behavior. | **High for first-action claims** |
| **Isolation / inherited state** | Fresh graphs and profile clearing help, but do not demonstrate complete app/simulator cleanup. | Arrival samples, cleanup failure propagation, and post-cleanup probes provide stronger evidence within declared boundaries. Unprobed stores and device/Gecko exclusions remain; reset globals do not establish concurrent-test safety. | **High for affected dependencies** |
| **Observation error becomes a valid-looking value** | Failed image decoding can become zero luminance, satisfying a dark-mode assertion without valid pixels. | Typed observation failures and unreadable probe values are better patterns. Their enforcement does not extend automatically to every specialized helper. | **High** |
| **Wrong measurement or coverage claim** | A History performance case measures snapshot/count work after opening the screen; certain default metrics target the runner. | Attempt evidence improves attribution, but does not itself validate metric targets or test intent. Factory exclusions and omitted resolutions require planned-versus-executed accounting. | **High when used for decisions** |
| **Transient success mistaken for durable completion** | Presence, count, or frame agreement can be sampled during an intermediate state. | Polling full readiness conditions is stronger than unrelated fulfilled waits, but conditions remain sequential; a first matching count can still be transient. | **High or Medium according to the claimed result** |

Concrete anchors: the iOS filter and report-only cases, ignored closure result, and performance boundary are directly inspectable. [DataManagementTests.swift:87](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/DataManagementTests.swift:87), [A11yUtils.swift:101](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/A11yUtils.swift:101), [AddCreditCardScreen.swift:151](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/AddCreditCardScreen.swift:151), [PerformanceTests.swift:161](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PerformanceTests.swift:161) Efficiency’s corresponding defenses are nonempty readiness, throwing required verbs, checked isolation, and explicit deletion outcomes. [PageReadiness.kt:115](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/PageReadiness.kt:115), [Verbs.kt:45](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/core/Verbs.kt:45), [StateProbe.kt:412](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/helpers/StateProbe.kt:412), [SettingsDeleteBrowsingDataTest.kt:56](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/tests/SettingsDeleteBrowsingDataTest.kt:56)

**The keep-both example explains why this matters:** accepting a picker’s `Replace` fallback and checking that the dialog closes does not prove two files were retained. The missing proof is the data-integrity outcome. Stronger arrival verification cannot supply it; establish the initial file, choose keep-both, then verify two distinct outputs and their relevant contents. [ShareToolbarTests.swift:189](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/ShareToolbarTests.swift:189), [DocumentPickerScreen.swift:128](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/firefox-ios-tests/Tests/XCUITests/PageScreens/DocumentPickerScreen.swift:128)

Apply the same standard to efficiency. Its helper accepting `count=0` can skip Find-in-Page assertion loops; browser helpers accepting `attempts=0` can return without executing their loops. These are verified API gaps, **not evidence that the inspected tests call those values**. Required positive work counts should reject zero; legitimate zero-result tests need explicit empty-result oracles. [FindInPagePage.kt:65](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/pageObjects/FindInPagePage.kt:65), [BrowserPage.kt:173](/Users/jackiejohnson/Workspace/firefox/mobile/android/fenix/app/src/androidTest/java/org/mozilla/fenix/ui/efficiency/pageObjects/BrowserPage.kt:173)

Fennec also contains useful protections: share tests check document metadata, the native accessibility audit fails on errors, and MappaMundi’s own wait helper checks its waiter result. The audit does not characterize all iOS waits, snapshots, or tests as defective. The [comparative taxonomy](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/efficiency-comparative-taxonomy.md) documents these strengths and the detailed exceptions on both platforms.

## Evaluation 3: what the Jira roadmap changes

I read MTE-5467 and selected relevant child issues, including selector resolution, identity, navigation, lifecycle, vacuity guards, probes, baseline measurement, factories, retirement, and the semantic-plan prototype. **The roadmap materially strengthens the rationale for continued investment.** It explicitly sequences trustworthy execution before expansion and protects first-attempt truth and retirement evidence. This is broader than a selector cleanup. [MTE-5467](https://mozilla-hub.atlassian.net/browse/MTE-5467)

| Planned or tracked work | Assessment against this audit |
| --- | --- |
| Semantic strategies; incremental migration through `resolve()`; retire legacy strategies and `mozGetElement` only after callers migrate | Directly addresses fragmented resolution and backend leakage. Shared changes require the full suite because the ticket reports prior merged/unmerged regressions. **Continue.** Also test wrong-target rejection; a suite that merely stays green cannot establish that. [MTE-5722](https://mozilla-hub.atlassian.net/browse/MTE-5722), [MTE-5716](https://mozilla-hub.atlassian.net/browse/MTE-5716), [MTE-5725](https://mozilla-hub.atlassian.net/browse/MTE-5725) |
| Stronger page anchors and model conformance | Addresses a real weakness also found here. Static catalog uniqueness is useful but cannot prove runtime uniqueness: containers, overlays, duplicate instances, and document identity still matter. **High priority.** Ticket counts describe its investigation, not a new census of this checkout. [MTE-6036](https://mozilla-hub.atlassian.net/browse/MTE-6036) |
| Empty-selector/build guards and page-versus-namespace classification | Correct response to vacuity. Current core code already rejects empty readiness/group success on inspected paths, so older ticket descriptions must be reconciled with landed code before scheduling duplicate work. Structural gates and runtime boundaries both matter. [MTE-5996](https://mozilla-hub.atlassian.net/browse/MTE-5996), [MTE-5997](https://mozilla-hub.atlassian.net/browse/MTE-5997) |
| Explicit navigation and state contracts | Aligns with observed-arrival requirements and fail-closed transitions. Preserve the distinction between page identity, operation readiness, and verified state effects. [MTE-5474](https://mozilla-hub.atlassian.net/browse/MTE-5474) |
| Declared lifecycle and probe registry with drift detection | Addresses the incompleteness of reset/probe coverage, not just selector reliability. Current code already has post-cleanup checks and propagated errors, so some older lifecycle defect descriptions are historical. Remaining exclusions and entry points still need reconciliation. [MTE-6052](https://mozilla-hub.atlassian.net/browse/MTE-6052), [MTE-6064](https://mozilla-hub.atlassian.net/browse/MTE-6064) |
| Comparable no-retry baseline and first-attempt attribution | Essential. The ticket explicitly rejects earlier reliability ratios derived from unequal retry regimes. This brief likewise makes no quantitative superiority claim. Verify provider-level retry configuration as well as local code. [MTE-5986](https://mozilla-hub.atlassian.net/browse/MTE-5986) |
| Factories, explainable selection, evidence-gated retirement | Sensible separation of candidate space from selected execution. Preserve exclusions, missing capabilities, manual gaps, and replacement frequency; conversion count is insufficient. [MTE-5504](https://mozilla-hub.atlassian.net/browse/MTE-5504), [MTE-5567](https://mozilla-hub.atlassian.net/browse/MTE-5567) |
| Experimental deterministic semantic-plan seam | Reasonable as the bounded, non-gating prototype described: typed evidence, explicit unsupported surfaces, no runtime LLM decisions, measured latency and overhead. Its 25-run sample is correctly framed as prototype evidence, not production reliability. Expansion should depend on a demonstrated use beyond duplicating the fluent facade. [MTE-6094](https://mozilla-hub.atlassian.net/browse/MTE-6094) |

Jira status is not proof that a safeguard is deployed, and an open ticket is not proof its historical defect still exists. The comparison credits current source separately from roadmap intent. The Google design document linked by MTE-5722 returned a deleted-file page; its contents were unavailable. This roadmap assessment uses the accessible ticket descriptions and acceptance criteria, not that missing document or every descendant/attachment.

Central `dispatch()/resolve()` enforcement is a good place to standardize required/optional semantics, scope, selection cardinality, backend capabilities, fresh resolution, deadlines, and typed failure. It should preserve meaningful distinctions between Compose, Espresso, and UIAutomator. It cannot alone supply business-result assertions, cleanup completeness, correct performance boundaries, or simultaneous observation of independent state channels.

## Evaluation 4: is the precision worth its cost?

**Continue the precision where it changes the meaning of a pass or makes a failure attributable.** A shared rule that rejects an empty required oracle protects every caller. A verified destination prevents downstream actions on a fictional page. A cleanup failure that fails the attempt prevents a green body from concealing contamination. These are high-value contracts.

Be more selective about additional modeling. A second representation of every app detail creates drift and review work; generalized recovery can suppress product bugs; central resolution has a large regression radius; broad generated matrices can consume infrastructure without increasing meaningful coverage. Neither code volume nor the number of modeled states is a success measure.

Three terms should remain separate:

- **Hermeticity:** declared inputs and mutable resources are controlled within an explicit boundary. Probe coverage and exclusions determine the strength of this claim.
- **Atomicity:** no relevant interleaving occurs during an operation. Remote UI reads and actions generally do not provide this guarantee. More assertions do not create it.
- **Oracle validity:** the observed result is sufficient for the property being claimed. Clean state and precise targeting help, but cannot invent the missing expected outcome.

Shared helpers can transparently handle routine mechanics for authors. Unexpected product failures and recovery attempts must remain visible in evidence. A pass after reloading or repeated actions must not be presented as proof that the first interaction worked. Prefer explicit setup recovery policies and observation polling over generic action retries.

The right funding unit is a **bounded tranche of demonstrated assurance improvements**, not an open-ended promise to eliminate UI flakiness. Measure defect rejection, first-attempt failure attribution, diagnostic time, runtime overhead, author effort, and maintenance burden. Compare representative workflows under equivalent runner, retry, fixture, and isolation conditions. No retrospective return-on-investment figure can be established from this source audit alone.

## Priorities and go/no-go acceptance gates

1. **First: close false-success paths.** On iOS, enforce required waits and real transition checkpoints; repair the clearest outcome and observation-error defects. In efficiency, close shortcut readiness/document identity, invalid zero-work parameters, and mandatory-resolution bypasses. Use the same standards on both sides.
2. **Next: prove shared contracts reject bad behavior.** Exercise an edge that does nothing, a wrong page sharing an anchor, an old document, duplicate targets, an empty required group, a resolver error, a false product outcome, and a cleanup leak. Each must fail or explicitly classify the unsupported claim at the correct boundary. Do not count skipping the case as successfully testing it.
3. **Then: reconcile lifecycle and coverage evidence.** Record declared isolation exclusions; retain first-attempt and recovery outcomes; reconcile planned, selected, executed, skipped, and omitted cases. Separate product, harness, state, runner/infrastructure, and unresolved failures without automatically calling every intermittent failure a test flake.
4. **Expand only after a representative pilot.** Require the targeted invalid cases to be rejected, valid workflows to remain usable, and overhead/triage/maintenance results to meet agreed budgets. Use the planned comparable no-retry baseline before publishing reliability claims or retiring coverage. Decide whether to retain or replace MappaMundi from the pilot’s correctness and ownership costs.

Negative controls should complement, not replace, normal suite execution. A test that passes against correct behavior and fails when its claimed behavior is deliberately broken offers stronger evidence than repeated green runs alone. More universal sleeps or more aggressive retries are not acceptance criteria.

## Evidence scope and supporting reports

Source baseline: Firefox iOS `a74221b132a95111c85322ae63a420a57303beda`; resolved MappaMundi `f56a6e483163a761adc8cd25c337db0ed1eac524`; Firefox/Fenix `b2cc20d169134292bc346ebcb1d87e3e29b07835`. Local source links are checkout-specific. Jira was read on 30 November 2026; historical descriptions were not assumed to match this baseline.

This is a source/API/architecture assessment with existing iOS result inspection and previously executed standalone macOS XCTest contract probes. The probes establish specific expectation/waiter semantics; they do not reproduce iOS UI races. No Android/iOS suite or comparative reliability experiment was run for this brief. No repository or Jira content was changed.

- [Detailed MappaMundi and harness audit](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/mappamundi-fenix-technical-audit.md): source findings F1–F13 and ownership boundaries.
- [Concrete snapshots and test counterexamples](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/mappamundi-snapshot-followup.md): conditional false passes and historical snapshot usage.
- [XCTest/XCUITest builtin analysis](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/xctest-builtins-technical-audit.md): synchronization, queries, expectations, snapshots, and measurement limits.
- [Comparative taxonomy](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/efficiency-comparative-taxonomy.md): efficiency implementation evidence, strengths, and residual gaps.
- [App redraw evaluation](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/ios-redraw-race-evaluation.md): supported app-side mechanisms, current mitigations, and unverified timing claims.
