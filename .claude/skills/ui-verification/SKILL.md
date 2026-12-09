---
name: ui-verification
description: Capture screenshots of the UI touched by the current diff. Use when asked to visually verify a UI change.
---

# UI verification

Capture the UI affected by the current branch's diff as screenshots on an iPhone 18 Pro simulator, then hand them to the user. Do **not** judge or annotate the captures; the user reviews them.

## Start the run

Before anything else, check that [AXe](https://www.axe-cli.com/) is installed (`command -v axe`); the skill drives the simulator with it (section 5). If it's missing, ask the user to install it (`brew install cameroncooke/axe/axe`) and stop; don't install it yourself.

Then create the run ID and output folder:

```bash
RUN_ID="uiv-$(date +%Y%m%d-%H%M%S)-$RANDOM"; OUT="${TMPDIR}ui-verification/$RUN_ID"
mkdir -p "$OUT"; echo "$OUT"
```

Shell variables don't survive between commands in every environment, so repeat the literal run ID and paths in later commands.

## 1. Read the diff

Diff against the branch's merge base with `origin/main` (the last commit before the branch's own changes), including uncommitted changes, so it shows what a pull request would. Fetch first: a stale local `main` gives an older merge base, and the diff then includes upstream commits that aren't part of the branch.

```bash
git fetch origin main
BASE=$(git merge-base HEAD origin/main)
git diff "$BASE"
```

If the diff is empty, tell the user and stop. From it, determine the **screens to capture**: map changed files to the screens that render them (view controllers, views, coordinators, cells, SwiftUI views, user scripts, strings). Follow call sites until you reach something reachable from the app's UI, and work out how to get there: a deep link if one exists (section 5), otherwise the tap path from a fresh launch. If a change cannot be reached from the UI (pure model or telemetry code), say so and skip it.

State the screens to the user before building.

## 2. Configuration

Every capture runs in one configuration: an **iPhone 18 Pro** (`com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro`) on the newest installed iOS runtime that supports it (iOS 27.2 for now; check with `xcrun simctl list runtimes`), in light appearance, portrait, at the default text size. If no installed runtime supports the device, stop and tell the user.

If the diff changes something this configuration can't show (dark or private colors, landscape layout, large text, other devices), say so when you list the screens.

## 3. Capture order

One agent reads the diff, builds the app once, captures the listed screens one at a time, and writes the report.

## 4. Simulators and the build

Other agents and the user may be using simulators at the same time. Never touch a simulator this run did not create.

- Create a capture simulator with `xcrun simctl create "<run-specific name>" <device type id> <runtime id>`. Append its UDID to `$OUT/simulators.txt`, then boot it and wait with `xcrun simctl bootstatus <udid> -b`. Shut it down and delete it when its captures are done, including on failure or interruption.
- Pass only this run's UDIDs to every `axe` and `xcrun simctl` command. Never use the `booted` alias, never pick a device from `axe list-simulators` or `simctl list`, and never shut down, erase, or delete a simulator this run did not create. If you find leftover `uiv-*` simulators from other runs, mention them to the user; don't delete them.
- If you serve a local test page, bind to a free port chosen at runtime, not a fixed one.

Run `./bootstrap.sh` from the root of the checkout, then build the `Fennec` scheme for the iOS Simulator **once**, into a path unique to the run, so a parallel build of another branch can't overwrite or lock it:

```bash
./bootstrap.sh
xcodebuild build -project firefox-ios/Client.xcodeproj -scheme Fennec \
  -destination 'generic/platform=iOS Simulator' ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
  -derivedDataPath "$OUT/DerivedData"
```

`ARCHS=arm64` matters: the generic destination otherwise also builds x86_64, roughly doubling build time. The build starts from an empty DerivedData, so expect about 4–5 minutes; run it in the background and wait for it. The app is at `$OUT/DerivedData/Build/Products/Debug-iphonesimulator/Client.app`. Bootstrap downloads the gitignored `firefox-ios/bin/nimbus-fml.sh` (without it the build fails in the Nimbus script phase), installs the pinned SwiftLint, and builds the user scripts. If it fails (for example, no network), stop and tell the user.

Install the build with `xcrun simctl install <udid> "<path to Client.app>"`. Read `CFBundleIdentifier` from the app's `Info.plist`, then launch with `xcrun simctl launch <udid> <bundle-id>` and these arguments from `BrowserKit/Sources/Common/Constants/LaunchArguments.swift` to suppress first-run UI:

```
FIREFOX_TEST FIREFOX_SKIP_INTRO FIREFOX_SKIP_WHATS_NEW FIREFOX_SKIP_ETP_COVER_SHEET FIREFOX_SKIP_CONTEXTUAL_HINTS FIREFOX_SKIP_TERMS_OF_USE SKIP_DEFAULT_BROWSER_ONBOARDING SKIP_APPLE_INTELLIGENCE FIREFOX_CLEAR_PROFILE
```

`FIREFOX_TEST` is required: the skip flags are only read by `UITestAppDelegate`, which the app uses only when `FIREFOX_TEST` is present. Without it, onboarding appears.

## 5. Drive the app

Always drive the simulator with [AXe](https://www.axe-cli.com/) (`axe`) for this skill, including in agentic development environments (ADEs) that provide their own device tools (its install is checked at the start of the run). Always pass `--udid`.

- Read the screen: `axe describe-ui --udid <udid>` returns a JSON tree. The useful keys are `type`, `AXLabel` and `AXUniqueId` (the accessibility identifier). It does not include system alerts.
- Tap by accessibility identifier or label rather than coordinates: `axe tap --id <id> --wait-timeout 5 --udid <udid>`, `axe tap --label "<label>" --element-type Button --udid <udid>`. Long press: `--hold 0.8`.
- Scroll to an element: `axe gesture scroll-down --until-label "<label>" --udid <udid>`. Prefer this over a fixed scroll.
- Type: `axe type '<text>' --udid <udid>`.
- Screenshot: `axe screenshot --output <file>.png --udid <udid>`.

### Getting to the start location

Launch the app with `FIREFOX_OPEN_URL:<url>` (read by `UITestAppDelegate`, so only together with `FIREFOX_TEST`). The app routes the URL once startup finishes, through the same `RouteBuilder.makeRoute(url:)` path as a link opened at cold launch. Repeat the argument to route several URLs in order.

```bash
xcrun simctl launch <udid> org.mozilla.ios.Fennec FIREFOX_TEST <skip flags…> "FIREFOX_OPEN_URL:fennec://deep-link?url=settings/theme"
```

Don't open URLs with `xcrun simctl openurl`: iOS may ask "Open in Firefox?" and hold the URL back until it is confirmed. If the build lacks `FIREFOX_OPEN_URL:` support, report it and stop.

Start URLs:

- Deep link: `<scheme>://deep-link?url=<path>`. The paths are in `firefox-ios/Client/Coordinators/Router/DeeplinkInput.swift`; app actions are in `Route.swift`. Useful ones: `settings/general`, `settings/theme`, `settings/homepage`, `settings/search`, `homepanel/bookmarks`, `homepanel/history`, `homepanel/downloads`, `homepanel/reading-list`, `homepanel/new-tab`.
- Web page: `<scheme>://open-url?url=<encoded url>`. Prefer this to a bare `https://` URL, which the app treats as being opened as the default browser (it sets the default-browser flag and records telemetry).

Read the internal URL scheme from `MozInternalURLScheme` in the built app's `Info.plist` (`fennec` for the Fennec scheme). One argument covers every existing route. For a screen without a route of its own (for example the summarizer or quick answers), open the closest route or web page and navigate from there. Don't add a route or launch argument per feature.

For web content, prefer a local page or a stable public page over anything that changes between runs.

### Data: inject it, never build it through the UI

When a screen needs data (history, bookmarks, many tabs), load it before launch rather than creating it with taps:

1. **Fixture launch arguments first.** The files live in the repository's `test-fixtures/` folder, which the build copies into the app.
   - `FIREFOX_LOAD_DB_NAMED:<file>`: a `places.db` with history and bookmarks, for example `testHistoryDatabase100-places.db` or `testBookmarksDatabase100-places.db`. Make new ones with `test-fixtures/generate-test-db.py`.
   - `LOAD_TABS_STATE_ARCHIVE_NAMED:<file>`: saved tabs, for example `tabsState20.archive`.
   - Both are a `fatalError` together with `FIREFOX_CLEAR_PROFILE`. Leave that flag out of fixture launches and start them with a fresh install.
2. **Fallback:** write files into the app's data container (`xcrun simctl get_app_container <udid> org.mozilla.ios.Fennec data`) before launch. This is untested and depends on internal paths and database schema versions; tell the user when you rely on it.

Add fixtures one at a time, as real verifications need them. There is no general fixture framework.

### Never patch the build

Capture the build exactly as its source builds it. Don't add test-only code during a run (patches break over time, you'd be verifying a modified app, and every run pays for it), and never commit verification-only code to the app beyond the `FIREFOX_OPEN_URL:` argument. If a screen can't be reached or set up with routes, fixtures and taps, report it as not captured.

## 6. Capture on arrival

Navigate directly on the capture simulator. Use `axe describe-ui` to confirm that an accessibility label, identifier, or value specific to the intended screen and state is visible after navigation settles. For example, look for `Website Dark Mode` after opening Theme Settings.

As soon as the intended state is visible, capture it on that same simulator. Use the first successful navigation for the final screenshot, including when you had to explore to reach it. Skip rehearsal, replay, and app or simulator restarts for that capture.

```bash
axe screenshot --output "$OUT/theme-settings.png" --udid <udid>
```

For multiple meaningful states, capture each as it appears and use distinct filenames such as `history-empty.png` and `history-populated.png`. If a capture fails, recover from the current state when possible. If the intended state remains unreachable, record the reason and save a diagnostic screenshot if it helps explain the failure.

## 7. Output

Every run writes `$OUT/report.md`, including runs that fail part-way. It contains, in this order:

1. A title with the branch name, then one line with the base's short hash (for example `merge base with origin/main (13c95cb20e)`) and a one-sentence summary of the diff.
2. One table row per captured screen, with screenshots for each captured state.
3. **Not captured:** any screen that could not be captured and why (missing runtime, unreachable screen, crash). Omit the section if everything was captured.

Then reply to the user with the folder path, the report, and the screenshots embedded inline. Do not add judgments about whether the UI looks correct.
