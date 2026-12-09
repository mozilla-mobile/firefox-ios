# 16. UI Verification Skill

Date: 2026-12-08

## Status

Proposed

## Context

More of our UI changes are now written with coding agents. An agent can build and unit test a change, but it can't tell whether the change looks right, and reviewers often have to check out a branch and run it in a simulator to see it. We want agents to capture the screens a diff touches, before and after the change, and hand the screenshots or videos to a person to review.

The space of configurations that could show a UI bug is large: iOS versions, themes, orientations, text sizes, and device sizes ranging from small iPhones to iPads and the iPhone Duo with its fold states. A first draft of the skill covered all of these with a pairwise matrix of six rows and six levels. Running it surfaced several problems. iOS 18 needs an older device type (the iPhone 17 and later can't run it) and a runtime that has to be downloaded by hand. Every extra row costs a simulator, minutes of wall time and tokens, and the number of levels made the choice harder than the verification itself.

Simulators are also a shared resource. The user and other agents may be using simulators at the same time, so a run must never touch a simulator it didn't create.

Reaching a screen reliably turned out to be the hardest part. Opening a deep link from outside the app with `simctl openurl` can trigger iOS 27's "Open in Firefox?" prompt, which appears inconsistently and holds the URL back until someone confirms it. Screens that need data, such as history, are slow and fragile to set up by tapping through the UI.

## Decision

We will add a `ui-verification` Claude skill in `.claude/skills/ui-verification`. It reads the diff from a base to the working directory, works out which screens the diff affects, and captures them on dedicated simulators. The base defaults to the branch's merge base with `main`, so the diff matches what a pull request would show; the user can pick `HEAD` instead, to check only uncommitted changes, or any other branch or commit. It captures modified screens on both the base and the working directory, and new screens on the working directory only. It never judges the captures; the person reviewing them does.

The default `baseline` level captures one configuration on an iPhone 18 Pro (latest iOS, light theme, portrait, default text size). `themes` captures the baseline in the light, dark and private themes. `custom` captures configurations the user writes out, one per line, in the form `<iOS> | <theme> | <orientation> | <text size>`, with `default` allowed for any field. The skill suggests a level and lists every configuration it plans to run, drawn from the diff, before it builds anything. Every option for each field is listed in the skill.

The model will do the reasoning once per screen: reading the diff, rehearsing the flow that reaches each screen, and writing it to a flow file. A shell script, `run-matrix.sh`, will then replay those flows on every configuration, without a model. The simulator is driven with [AXe](https://www.axe-cli.com/), whose batched steps keep recordings at a human pace. Landscape configurations are rotated with `xcrun devicectl device orientation set`, the command-line form of DeviceHub's rotate, rather than with keyboard shortcuts sent to DeviceHub's window, which would take focus from the user and couldn't target one simulator among several. Each run creates its own simulators, named after the run, and deletes them when it ends.

We will add one launch argument to the app, `FIREFOX_OPEN_URL:<url>`, read by `UITestAppDelegate`. It routes the URL through `RouteBuilder.makeRoute(url:)` once startup finishes, the same path a URL opened at cold launch takes, so no system prompt appears. It is one generic argument that covers every existing route, rather than one per feature. The skill requires it and never opens URLs with `simctl openurl`.

Data a screen needs will be injected with the existing fixture launch arguments (`FIREFOX_LOAD_DB_NAMED:` and `LOAD_TABS_STATE_ARCHIVE_NAMED:`) and files from `test-fixtures/`, never built through the UI. We will add fixtures one at a time, as real verifications need them. We will not patch the before or after builds with test-only code, and we will not commit verification-only code to the app beyond the launch argument.

The skill will support video capture. Every run will write a `report.md` with its captures and anything that couldn't be captured and why. The report will show before and after captures side by side when both are available. It will also report the time each step and configuration took and the tokens used, with an estimated cost at API list prices.

The planned scope also includes these capabilities.

- **More devices.** Support a small iPhone (iPhone SE), a large iPhone (iPhone 18 Pro Max), an iPad Pro in landscape and in Split View, and the iPhone Duo with its folded and unfolded states. The runner already accepts a device type per row.
- **iOS 18.** Capture on an iPhone 16 using the iOS 18.2 runtime, which requires a manual download from the Apple developer site.
- **More orientations.** Add landscape right and portrait upside down.
- **More levels.** Add `accessibility`, `layout`, `targeted` (configurations selected from the diff), and `full` (a pairwise matrix across all configuration axes).
- **More fixtures.** Expand fixture coverage beyond the history database used so far. The tabs archive and writing files into the app's data container are already documented and still need verification in the skill.
- **Multiple windows on iPad.** Capture UI across multiple app windows.
- **CI.** Run the skill in CI, including for pull requests that change UI code.

### Rollout

1. Capture screenshots of the current checkout in the baseline configuration.
2. Add before and after screenshots.
3. Add levels and configurations.
4. Add video capture.
5. Add timing and cost reporting.

The additional devices, runtime, orientations, levels, fixtures, iPad window support, and CI integration are part of the decision. Their rollout order is open.

## Consequences

### Positive

- Reviewers can use before and after captures to review UI changes. CI can provide those captures without a local checkout.
- The choice of level is small, and the skill proposes it, so a run starts quickly. `custom` still allows any combination of the supported fields.
- Configurations run in parallel without a model, so adding one costs simulator time but almost no tokens.
- Runs can't disturb simulators that the user or other agents are using.
- `FIREFOX_OPEN_URL:` makes reaching a screen reliable, and UI tests can use it too.
- The report makes the time and cost of each run visible, so we can judge whether verification is worth it as it grows.

### Negative

- The initial single-device configuration can miss layout bugs on small screens, large screens, iPads and the iPhone Duo.
- Regressions specific to iOS 18, the last release before Liquid Glass, can slip through until iOS 18 coverage lands.
- Landscape screenshots have to be rotated with `sips` because AXe captures them in the portrait framebuffer.
- Before and after captures require a build for the checkout and another for the base, adding several minutes and using more disk space.
- Flows can still break when the UI they tap through changes, and fixing them costs another rehearsal.
- The app carries one launch argument whose only purpose is testing and verification.

## References

- [AXe](https://www.axe-cli.com/)
- Skill: `.claude/skills/ui-verification/SKILL.md`
- Launch argument: `BrowserKit/Sources/Common/Constants/LaunchArguments.swift`
