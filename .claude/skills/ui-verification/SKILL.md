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
SKILL_DIR=.claude/skills/ui-verification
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

## 3. Who does what

Reasoning happens once per screen. Running the captures is mechanical and is done by a script, not by agents.

1. **Main agent:** reads the diff (section 1), starts the build (section 4), and writes the matrix file (section 7).
2. **Rehearsal:** for each screen, work out the flow and write its flow file (sections 5–6).
   - One or two screens: the main agent rehearses them itself.
   - Three or more screens: start one subagent per screen on **Sonnet**, in parallel, in the foreground. Give each one the screen, how to reach it, what the diff changed there, its own run ID prefix (`$RUN_ID-r<n>`), the built `.app` path, and sections 4, 5 and 6 of this skill. It creates and deletes its own rehearsal simulator and returns only the path of its flow file. Don't use Haiku; rehearsal means reading accessibility trees and adapting to layouts.
3. **Runner:** `run-matrix.sh` (section 7) captures every screen on its own simulator. No model is involved.
4. **Repair:** if a capture fails, fix that flow, then re-run with a matrix file listing only the failed screens.

## 4. Simulators and the build

Other agents and the user may be using simulators at the same time. Never touch a simulator this run did not create.

- Rehearsal simulators: create one with `xcrun simctl create "$RUN_ID-r<n>" <device type id> <runtime id>`, then boot it and wait with `xcrun simctl bootstatus <udid> -b`. Delete it when rehearsal is done, including when it fails.
- The runner creates its own simulators, tracks them in `$OUT/simulators.txt`, and deletes them.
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

Launch the app with the arguments that suppress first-run UI (from `BrowserKit/Sources/Common/Constants/LaunchArguments.swift`); the runner adds them itself:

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

Don't open URLs with `xcrun simctl openurl`: iOS may then ask "Open in Firefox?", not every time, and hold the URL back until it is confirmed. The runner stops if the build has no `FIREFOX_OPEN_URL:` argument.

Start URLs:

- Deep link: `<scheme>://deep-link?url=<path>`. The paths are in `firefox-ios/Client/Coordinators/Router/DeeplinkInput.swift`; app actions are in `Route.swift`. Useful ones: `settings/general`, `settings/theme`, `settings/homepage`, `settings/search`, `homepanel/bookmarks`, `homepanel/history`, `homepanel/downloads`, `homepanel/reading-list`, `homepanel/new-tab`.
- Web page: `<scheme>://open-url?url=<encoded url>`. Prefer this to a bare `https://` URL, which the app treats as being opened as the default browser (it sets the default-browser flag and records telemetry).

Read the internal URL scheme from `MozInternalURLScheme` in the built app's `Info.plist` (`fennec` for the Fennec scheme). One argument covers every existing route. A screen without a route of its own (for example the summarizer or quick answers) is reached by opening the closest route or web page, then a tap step or two in the flow. Don't add a route or launch argument per feature.

For web content, prefer a local page or a stable public page over anything that changes between runs.

### Data: inject it, never build it through the UI

When a screen needs data (history, bookmarks, many tabs), load it before launch rather than creating it with taps:

1. **Fixture launch arguments first,** in the flow's `# launch:` header. The files live in the repository's `test-fixtures/` folder, which the build copies into the app.
   - `FIREFOX_LOAD_DB_NAMED:<file>`: a `places.db` with history and bookmarks, for example `testHistoryDatabase100-places.db` or `testBookmarksDatabase100-places.db`. Make new ones with `test-fixtures/generate-test-db.py`.
   - `LOAD_TABS_STATE_ARCHIVE_NAMED:<file>`: saved tabs, for example `tabsState20.archive`.
   - Both are a `fatalError` together with `FIREFOX_CLEAR_PROFILE`, so the runner leaves that flag out for flows that use them and reinstalls the app before each such capture instead.
2. **Fallback:** write files into the app's data container (`xcrun simctl get_app_container <udid> org.mozilla.ios.Fennec data`) before launch. This is untested and depends on internal paths and database schema versions; tell the user when you rely on it.

Add fixtures one at a time, as real verifications need them. There is no general fixture framework.

### Never patch the build

Capture the build exactly as its source builds it. Don't add test-only code during a run (patches break over time, you'd be verifying a modified app, and every run pays for it), and never commit verification-only code to the app beyond the `FIREFOX_OPEN_URL:` argument. If a screen can't be reached or set up with routes, fixtures and taps, report it as not captured.

## 6. The flow file

Rehearse each screen step by step with `describe-ui` and taps until the flow works, then write it down as `$OUT/flows/<screen>.flow`. The runner replays it on a fresh simulator. If a screen has two or three meaningful states (for example empty and populated), capture each with its own `screenshot <label>` line.

```
# start: deep-link:homepanel/history
# launch: FIREFOX_LOAD_DB_NAMED:testHistoryDatabase100-places.db
# ready: Recently Closed
screenshot list
```

- `# start:` is `deep-link:<path>`, `url:<http(s) url>`, or `none`. The runner launches the app fresh, routed to the start location (section 5).
- `# ready:` is text contained in the accessibility label, identifier or value of an element that only shows once the start location has loaded and is the right screen (for example `Website Dark Mode` for `settings/theme`). Always set it. The runner waits until it is on screen (25 s at most) before running steps, which covers startup, routing, animations and page loads, and fails the capture if it never appears, which catches failed routes and unexpected sheets instead of capturing the wrong screen.
- `# launch:` adds launch arguments, space separated, for fixtures (section 5), for example `# launch: FIREFOX_LOAD_DB_NAMED:testHistoryDatabase100-places.db`.
- Other lines are `axe batch` steps (`tap`, `swipe`, `gesture`, `type`, `key`, `button`, `sleep`, …), run in order.
- `ready <label or id>` waits for an element the same way as `# ready:`. Put one after every tap that opens a sheet, menu, page or screen, before the next tap or capture, so each step acts on the screen it expects.
- `screenshot <label>` captures the current state. Without any, the runner takes one screenshot at the end.
- `axe <command …>` runs a standalone AXe command that isn't a batch step. The runner appends `--udid`.

Before running the matrix, replay each flow once on the rehearsal simulator to confirm it works from a fresh launch.

## 7. Run the matrix

Write `$OUT/matrix.tsv`, one tab-separated line per simulator, listing the screens it captures. With one configuration this is a single `baseline` row:

```
# row  device_type_id  runtime_id  screens
baseline	com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro	com.apple.CoreSimulator.SimRuntime.iOS-27-2	theme-settings,history
```

Resolve the runtime ID with `xcrun simctl list runtimes`. Then run, in the foreground:

```bash
.claude/skills/ui-verification/run-matrix.sh --app <path to .app> --matrix "$OUT/matrix.tsv" \
  --flows "$OUT/flows" --out "$OUT" --run-id "$RUN_ID" [--jobs 3]
```

- `--jobs` is how many rows (and therefore simulators) run at once. Default 3; don't go above 4.
- The runner deletes every simulator it created when it finishes, fails, or is interrupted.

It writes the screenshots and `results.tsv` (`row screen status file note`) to `$OUT`, with logs in `$OUT/logs/<row>.log`. Status is `ok` or `failed` (step, launch, or install failed, or the `ready` element never appeared; read the row's log and the `-not-ready.png` screenshot, if any).

## 8. Output

Every run writes `$OUT/report.md`, including runs that fail part-way. It contains, in this order:

1. A title with the branch name, then one line with the base's short hash (for example `merge base with origin/main (13c95cb20e)`) and a one-sentence summary of the diff.
2. One table row per screen from `results.tsv`, with its screenshot.
3. **Not captured:** any screen that could not be captured and why (missing runtime, unreachable screen, crash). Omit the section if everything was captured.

Then reply to the user with the folder path, the report, and the screenshots embedded inline. Do not add judgments about whether the UI looks correct.
