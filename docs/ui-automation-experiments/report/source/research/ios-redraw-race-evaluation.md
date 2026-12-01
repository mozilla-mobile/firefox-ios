# Firefox iOS redraws and UI automation races

There is concrete evidence for the app-side problem behind the concern: excessive Redux-driven homepage updates have caused user-visible hangs, and current menu code contains paths that remove and recreate controls. Existing XCTest activity records also show substantial elapsed time between existence checks, target resolution and event synthesis. Together these support a real observation-to-action race mechanism.

They do not verify that every page redraws five to nine times at three-to-five-millisecond intervals, that old and new screens are unintentionally stacked, or that a particular failure resulted from XCTest reusing a stale internal snapshot. Those are distinct claims requiring correlated runtime evidence. The current app also includes mitigations that must be credited.

This addendum uses Firefox iOS `a74221b132a95111c85322ae63a420a57303beda`, the previously audited MappaMundi pin, installed Xcode 27.1 headers, historical Mozilla changes, and an existing passing simulator test's activity records. No app or test sources were changed and no additional UI tests were run.

## Evidence for the application update problem

### Historical excessive updates are documented

Mozilla PR #29028, opened August 28, 2025, describes too many tracking-protection Redux actions causing excessive diffable-data-source reloads. Its description explicitly treats the proposed change as a release workaround. It was closed; the overlapping homepage guard was merged through #29038 on August 29, whose stated purpose was to fix a menu-presentation hang by avoiding unnecessary homepage data-source rebuilds. These establish an actual app responsiveness problem, not merely an automation hypothesis. [PR #29028](https://github.com/mozilla-mobile/firefox-ios/pull/29028), [merged PR #29038](https://github.com/mozilla-mobile/firefox-ios/pull/29038).

The current homepage still has the associated TODO and a `homepageState != state` guard around its data-source refresh. Local history traces that guard to commit `99240297d1e88a8e4b668ff00e5d35ae9e73d381`. The data source constructs an `NSDiffableDataSourceSnapshot` and applies it with configurable animation and a completion callback. This is an **application data-source snapshot**, distinct from an **XCTest accessibility snapshot**. The former can cause UI updates that invalidate assumptions made from the latter. [HomepageViewController.swift:442](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Frontend/Home/Homepage/HomepageViewController.swift:442), [HomepageDiffableDataSource.swift:121](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Frontend/Home/Homepage/HomepageDiffableDataSource.swift:121), [HomepageDiffableDataSource.swift:204](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Frontend/Home/Homepage/HomepageDiffableDataSource.swift:204)

This evidence dates to 2025. It supports the failure class but does not establish that it is the exact implementation or incident investigated several years earlier.

### Current code can replace controls after state changes

`MainMenuViewController.newState` updates menu state and, unless navigating or dismissing, reloads menu content. That calls through `MenuMainView.reloadDataView` and `MenuTableView.reloadTableView` to `UITableView.reloadData`. The square-menu cell's configuration removes its arranged views and builds new `MenuSquareView` instances. [MainMenuViewController.swift:466](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Frontend/Browser/MainMenu/Views/MainMenuViewController.swift:466), [MenuMainView.swift:147](/Users/jackiejohnson/Workspace/firefox-ios/BrowserKit/Sources/MenuKit/MenuMainView.swift:147), [MenuTableView.swift:65](/Users/jackiejohnson/Workspace/firefox-ios/BrowserKit/Sources/MenuKit/MenuTableView.swift:65), [MenuTableViewHelper.swift:27](/Users/jackiejohnson/Workspace/firefox-ios/BrowserKit/Sources/MenuKit/MenuTableViewHelper.swift:27), [MenuSquaresViewContentCell.swift:75](/Users/jackiejohnson/Workspace/firefox-ios/BrowserKit/Sources/MenuKit/MenuSquaresViewContentCell.swift:75)

That is a concrete control-replacement mechanism. It does not imply that every state update recreates every control, or prove that an accessibility snapshot or event overlapped replacement in a particular test. The explicit removal also means this path is not evidence that old views simply accumulate on top of new views.

Homepage initialization can dispatch several configuration actions. Notification-permission configuration awaits an asynchronous result; top-site retrieval awaits its data and dispatches a later update. Serial UI execution therefore does not imply that all content is complete when the first page element appears. [HomepageMiddleware.swift:84](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Frontend/Home/Homepage/Redux/HomepageMiddleware.swift:84), [HomepageMiddleware.swift:127](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Frontend/Home/Homepage/Redux/HomepageMiddleware.swift:127), [TopSitesMiddleware.swift:160](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Frontend/Home/Homepage/TopSites/TopSitesMiddleware.swift:160)

### Current mitigations narrow the claim

The store is `@MainActor`, processes actions through a queue, and suppresses notifications when the overall state is unchanged. Subscriptions also suppress unchanged selected state. The homepage has its own refresh guard, and the toolbar avoids reconfiguring an unchanged model. [Store.swift:11](/Users/jackiejohnson/Workspace/firefox-ios/BrowserKit/Sources/Redux/Store.swift:11), [Store.swift:24](/Users/jackiejohnson/Workspace/firefox-ios/BrowserKit/Sources/Redux/Store.swift:24), [Store.swift:101](/Users/jackiejohnson/Workspace/firefox-ios/BrowserKit/Sources/Redux/Store.swift:101), [Subscription.swift:57](/Users/jackiejohnson/Workspace/firefox-ios/BrowserKit/Sources/Redux/Subscription.swift:57), [AddressToolbarContainer.swift:470](/Users/jackiejohnson/Workspace/firefox-ios/firefox-ios/Client/Frontend/Browser/Toolbars/AddressToolbarContainer.swift:470)

These are real protections against redundant work and reentrant action processing. They do not make a sequence of asynchronous updates and remote automation requests one transaction. A race between separately ordered operations remains possible without a simultaneous memory data race.

State dispatches, view reconfiguration, layout passes, accessibility-tree changes and displayed frames are different events. In particular, `setNeedsLayout` defers work and can consolidate several invalidations into one update cycle. Counting Redux callbacks cannot establish a redraw or frame frequency. [Apple layout scheduling](https://developer.apple.com/documentation/uikit/uiview/setneedslayout()).

## What the existing test trace establishes

The previously collected `BookmarksTests.testBookmarkLibraryAddDeleteBookmark()` activity record contains this sequence. Times below are relative to the start of the last listed existence check; they are activity-start timestamps, not private snapshot-capture or event-delivery timestamps.

| Activity | Relative start |
| --- | --- |
| Check menu-button existence | 0 ms |
| Begin menu-button tap and idle wait | 81 ms |
| Find menu button inside tap | 83 ms |
| Check for interrupting elements | 171 ms |
| Synthesize event | 267 ms |
| Wait for app idle after synthesis | 683 ms |

The find-to-synthesis start gap is approximately **184 ms** in this example. That supports the concern that the automation sequence can span much longer than a few milliseconds. It does **not** measure IPC cost alone, prove that the target changed during that interval, or establish a normal latency distribution. The test passed. It also demonstrates that the tap contains its own find stage, rather than establishing that it blindly uses the preceding existence observation.

The [timing excerpt and provenance](/Users/jackiejohnson/Documents/Codex/2026-11-30/i-x20/outputs/ios-redraw-timing-evidence.json) preserve the relevant records. They come from the existing November 30 Fennec result bundle on an iPhone 18 Pro simulator running iOS 27.0; they are not measurements from a new instrumented reproduction.

## What XCTest does and does not guarantee

Apple's historical query architecture explicitly describes accessibility snapshots and transport/serialization costs, then remote query evaluation, reduced snapshots and first-match optimizations. This supports examining the machinery beneath public locators. It does not specify current private cache lifetimes. [Apple WWDC17 query architecture](https://devstreaming-cdn.apple.com/videos/wwdc/2017/409cjm7echviyzl/409/409_whats_new_in_testing.pdf?dl=1).

The installed `XCUIElement` header describes elements as dynamic query handles and states that event APIs resolve the element. Its `isHittable` contract concerns computing a hit point. Apple also documents an action pipeline with idleness, query evaluation and input synthesis. These mechanisms provide synchronization, but no cited contract makes a separate existence assertion and a later tap atomic or guarantees completion of the app's domain operation. [XCUIElement.h:42](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElement.h:42), [XCUIElement.h:62](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElement.h:62), [XCUIElement.h:95](/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/Headers/XCUIElement.h:95), [Apple WWDC15 event pipeline](https://devstreaming-cdn.apple.com/videos/wwdc/2015/406o0doszwo8r15m/406/406_ui_testing_in_xcode.pdf?dl=1).

At least four mechanisms need to remain distinct:

1. **Captured observation ages:** an explicit snapshot was correct at capture, but the app changes before the test uses its contents to authorize an action.
2. **Correct re-resolution finds a replacement:** the old view disappears, and the query finds its intended successor. This can be correct behavior; view-object identity need not be stable when semantic identity is stable.
3. **Re-resolution selects the wrong match:** a positional or broad query finds a different record or overlapping control. This is an identity problem even if the new observation is perfectly fresh.
4. **Target changes during action processing:** resolution and eventual input handling concern different UI generations. The app may ignore the event, receive it on another target, or transition again. Determining which occurred needs app-side evidence.

There is a fifth possibility: the accessibility representation is temporarily out of step with visible layout. That is different from test-side cache reuse. An element in the accessibility hierarchy also need not be hittable or visible; hierarchy presence alone cannot distinguish these explanations.

The quoted five-to-nine updates, three-to-five-millisecond spacing and twenty-millisecond IPC estimate remain unverified. The broader mechanism is supported without needing those exact numbers to be true.

## How this changes the audit

| Concern | Revised interpretation |
| --- | --- |
| Attribution of flakes | Give app-side update churn explicit weight. A failure can expose unstable application behavior rather than a defective locator or graph library. Do not label every intermittent result a test defect. |
| Snapshot use | A snapshot is not inherently an anti-pattern. One capture can improve consistency across several attribute reads and reduce repeated query overhead. The problem is using it beyond the temporal or semantic claim it supports. |
| First-match optimization | Can be appropriate for a precisely scoped, semantically unique target and reduce expensive query work. Broad or positional first matches remain dangerous; performance does not establish identity. |
| MappaMundi arrival checks | More important under churn. Optional checks and direct `nowAt` assignment still cannot establish the page reached a usable state. The library does not cause the app redraws and should not be blamed for that architecture. |
| Polling and extra prechecks | More assertions do not automatically make an interaction safer. They add observations and can lengthen the interval before the action. Require the right state, resolve near use, and verify the outcome. |
| Coordinate fallback and repeat taps | Churn helps explain why workarounds were introduced. A coordinate action still needs correct targeting and effect verification; repeating an accepted action can produce duplicate effects. |
| Missing behavior oracles | Unchanged. Redraws do not justify omitting filtered results, accepting replacement in a keep-both test, or reporting accessibility violations without failing. |
| Performance and isolation findings | Unchanged as correctness findings. Extra render/query work can affect measurements, but does not put omitted navigation inside the measured interval or select the right process. |
| Efficiency comparison | Narrow the claim: its contracts improve observation and failure enforcement, but fresh probes do not make Android immune to the same observation-to-action gap. App readiness signals and behavioral outcomes are still needed. |

MappaMundi's predicate-wait helper does check the waiter result and invokes its timeout handler. The concern is the integration's optional/weak predicates and callers' assumptions, not an assertion that all MappaMundi waiting is broken. [Wait.swift:35](/Users/jackiejohnson/Library/Developer/Xcode/DerivedData/Client-cmybeahnzbgjqicbddeoggubujtv/SourcePackages/checkouts/MappaMundi/Sources/Wait.swift:35)

A single coherent hierarchy capture can be a sound way to check a relation **at capture time**. It cannot establish that the relation persists until a later interaction. Conversely, replacing it with separate live reads can create a mixed observation from two UI generations. The appropriate design depends on the claim, not a blanket preference for snapshot-free code.

## What would verify the precise historical mechanism

An instrumented reproduction should choose one affected page and preserve its normal update behavior. Record a common monotonic timeline with navigation/request identity, store revision, relevant state changes, data-source update begin/completion, control creation/removal, and the app's actual action-handler entry. Correlate those with test query/action boundaries and existing XCTest nested activities. Cross-process timestamps need an explicitly aligned clock; test activity times alone do not timestamp Apple's internal captures.

Record the logical target identity separately from object identity and position. For a suspected overlapping-screen issue, also record owning controller, window, presentation generation, visibility and hit-test recipient. This distinguishes harmless recreation from duplicated interactive surfaces or an event delivered to an unintended target.

The decisive evidence is a trace showing the observation's target generation, replacement before delivery, and what actually received or rejected the input. Public XCTest activity logs may not reveal its exact internal snapshot timestamp; a minimal controlled UI that replaces a named target at known times can test externally observable behavior without pretending to inspect private caches.

Use lightweight signposts and compare instrumented versus uninstrumented runs. Taking full accessibility snapshots every few milliseconds would itself change scheduling. Ordinary screenshots or video cannot reliably resolve every three-to-five-millisecond hierarchy change.

For remediation, expose readiness tied to the operation: relevant data loaded, the corresponding UI update applied, the correct document or record active, and the target ready for that action. A generic main-thread-idle flag or arbitrary quiet delay is weaker. Still verify the action's effect, because a ready observation is not a lock on future UI state. If an app cannot keep an intended control usable long enough for a normal interaction, fixing that app behavior is part of the solution; retries must not silently hide it.
