# 16. UI Verification Skill

Date: 2026-12-08

## Status

Proposed

## Context

More of our UI changes are now written with coding agents. An agent can build and unit test a change, but it can't tell whether the change looks right, and reviewers often have to check out a branch and run it in a simulator to see it. We want agents to capture the screens a diff touches, before and after the change, and hand the screenshots or videos to a person to review.

UI bugs can depend on the iOS version, theme, orientation, text size, or device. The skill will support verification across all five dimensions, including iOS 18, small and large iPhones, iPads, and the folded and unfolded states of the iPhone Duo. Routine runs will use one default configuration to limit simulator use and run time. Runs that include iOS 18 will require a compatible older device type and a separately downloaded runtime.

Simulators are also a shared resource. The user and other agents may be using simulators at the same time, so a run must never touch a simulator it didn't create.

The skill needs to reach each screen reliably. Opening a deep link from outside the app with `simctl openurl` can trigger iOS 27's "Open in Firefox?" prompt, which can hold the URL back until someone confirms it. Screens that need data, such as history, are slow and fragile to set up by tapping through the UI.

## Decision

We will add a `ui-verification` Claude skill in `.claude/skills/ui-verification`. It reads the diff from a base to the working directory, works out which screens the diff affects, and captures them on dedicated simulators. The base defaults to the branch's merge base with `main`, so the diff matches what a pull request would show; the user can pick `HEAD` instead, to check only uncommitted changes, or any other branch or commit. It captures modified screens on both the base and the working directory, and new screens on the working directory only. It never judges the captures; the person reviewing them does.

The skill will offer a default baseline, custom configurations, and built-in presets for common verification needs. The baseline uses an iPhone 18 Pro with the latest iOS, light theme, portrait orientation, and default text size. Users can choose their own combination of supported settings or select a preset such as themes, which captures light, dark, and private mode. Before building, the skill will use the diff to recommend a choice and list the configurations it plans to run.

The model will do the reasoning once per screen: reading the diff, rehearsing the flow that reaches each screen, and writing it to a flow file. A shell script, `run-matrix.sh`, will then replay those flows on every configuration, without a model. The simulator is driven with [AXe](https://www.axe-cli.com/), whose batched steps will keep recordings at a human pace. Landscape configurations are rotated with `xcrun devicectl device orientation set`, the command-line form of DeviceHub's rotate, rather than with keyboard shortcuts sent to DeviceHub's window, which would take focus from the user and couldn't target one simulator among several. Each run creates its own simulators, named after the run, and deletes them when it ends.

We will add one launch argument to the app, `FIREFOX_OPEN_URL:<url>`, read by `UITestAppDelegate`. It routes the URL through `RouteBuilder.makeRoute(url:)` once startup finishes, the same path a URL opened at cold launch takes, so no system prompt appears. It is one generic argument that covers every existing route, rather than one per feature. The skill requires it and never opens URLs with `simctl openurl`.

Multi-configuration runs will capture configurations in parallel up to a configurable limit. Each configuration gets its own simulator, and simultaneous runs use separate build and output directories. The runner can use SimSlim when available to reduce background service overhead on simulators it created. It will target each simulator by UDID and use a profile that preserves the services required by the capture. Configurations that need the full set of simulator services can run with the standard simulator settings.

Data a screen needs will be injected with the existing fixture launch arguments (`FIREFOX_LOAD_DB_NAMED:` and `LOAD_TABS_STATE_ARCHIVE_NAMED:`) and files from `test-fixtures/`, never built through the UI. We will add fixtures one at a time, as real verifications need them. We will not patch the before or after builds with test-only code, and we will not commit verification-only code to the app beyond the launch argument.

The skill will support video capture. Every run will write a `report.md` with its captures and anything that couldn't be captured and why. The report will show before and after captures side by side when both are available. It will also report the time each step and configuration took and the tokens used, with an estimated cost at API list prices.

The planned scope also includes these capabilities.

- **More devices.** Support a small iPhone (iPhone SE), a large iPhone (iPhone 18 Pro Max), an iPad Pro in landscape and in Split View, and the iPhone Duo with its folded and unfolded states.
- **iOS 18.** Capture on an iPhone 16 using the iOS 18.2 runtime, which requires a manual download from the Apple developer site.
- **More orientations.** Add landscape right and portrait upside down.
- **Built-in presets.** Include accessibility, layout, targeted coverage based on the diff, and full pairwise coverage across configuration dimensions.
- **More fixtures.** Expand beyond history fixtures. Verify saved-tab fixtures and evaluate writing files into the app's data container when a launch argument cannot load the required data.
- **Multiple windows on iPad.** Capture UI across multiple app windows.
- **CI.** Run the skill in CI, including for pull requests that change UI code.

## Consequences

### Positive

- Reviewers can use before and after captures to review UI changes. CI can provide those captures without a local checkout.
- The baseline and built-in presets give users a quick starting point. Custom configurations cover specific combinations of supported settings.
- Configurations run in parallel without a model, so adding one costs simulator time but almost no tokens.
- Runs can't disturb simulators that the user or other agents are using.
- `FIREFOX_OPEN_URL:` makes reaching a screen reliable, and UI tests can use it too.
- The report makes the time and cost of each run visible, so we can judge whether verification is worth it as it grows.

### Negative

- Choosing the wrong configurations can miss layout bugs on small screens, large screens, iPads and the iPhone Duo.
- The baseline configuration uses the latest iOS, so detecting iOS 18 regressions requires a separate configuration.
- Before and after captures require a build for the checkout and another for the base, adding several minutes and using more disk space.
- Flows can still break when the UI they tap through changes, and fixing them costs another rehearsal.
- The app carries one launch argument whose only purpose is testing and verification.

## References

- [AXe](https://www.axe-cli.com/)
- [SimSlim](https://github.com/mobai-app/simslim)
- Skill: `.claude/skills/ui-verification/SKILL.md`
- Launch argument: `BrowserKit/Sources/Common/Constants/LaunchArguments.swift`
