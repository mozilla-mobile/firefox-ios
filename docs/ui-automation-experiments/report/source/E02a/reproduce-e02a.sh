#!/bin/bash
# Run only E02a in an already bootstrapped checkout containing the experiment patch.
# The original result is two passing cases and three failing mode-contract assertions (hypothesis; inspect results).
# Exit 65 alone is not reproduction: inspect the test identities and failure locations.
set -u
if [ "$#" -ne 3 ]; then
    echo "Usage: $0 REPOSITORY SIMULATOR_UDID NEW_OUTPUT_DIRECTORY" >&2
    exit 2
fi
EXPERIMENT_REPO=$(cd "$1" && pwd) || exit 2
EXPERIMENT_DEVICE=$2
mkdir "$3" || exit 2
EXPERIMENT_OUTPUT=$(cd "$3" && pwd) || exit 2
cd "$EXPERIMENT_REPO" || exit 2
if [ ! -f firefox-ios/Client.xcodeproj/project.pbxproj ]; then
    echo "Expected a bootstrapped firefox-ios monorepo with the E02a patch applied." >&2
    exit 2
fi
EXPERIMENT_BASE=$(git rev-parse HEAD) || exit 2
printf '%s\n' "$EXPERIMENT_BASE" > "$EXPERIMENT_OUTPUT/repository-commit.txt"
git diff --binary > "$EXPERIMENT_OUTPUT/working-tree.patch"
xcodebuild -version > "$EXPERIMENT_OUTPUT/xcode-version.txt" 2>&1
xcrun simctl list devices -j > "$EXPERIMENT_OUTPUT/simulators.json" 2>&1
EXPERIMENT_DERIVED="${EXPERIMENT_DERIVED_DATA:-$EXPERIMENT_OUTPUT/DerivedData}"
EXPERIMENT_ARGS=(
    -project firefox-ios/Client.xcodeproj -scheme Fennec
    -testPlan FullFunctionalTestPlan
    -only-testing:XCUITests/ModeStateExperimentTests
    -only-testing:XCUITests/PrivateBrowsingTest/testPrivateBrowserPanelView
    -destination "platform=iOS Simulator,id=$EXPERIMENT_DEVICE"
    -derivedDataPath "$EXPERIMENT_DERIVED"
    -parallel-testing-enabled NO -enableCodeCoverage NO CODE_SIGNING_ALLOWED=NO
)
# Optional reuse of an already resolved package cache, as used in the recorded run.
# Without it, Xcode resolves packages normally; compare the resolved MappaMundi revision.
if [ -n "${EXPERIMENT_SOURCE_PACKAGES:-}" ]; then
    EXPERIMENT_ARGS+=(
        -clonedSourcePackagesDirPath "$EXPERIMENT_SOURCE_PACKAGES"
        -disableAutomaticPackageResolution -skipPackageUpdates
    )
fi
xcodebuild build-for-testing "${EXPERIMENT_ARGS[@]}" > "$EXPERIMENT_OUTPUT/build.log" 2>&1
EXPERIMENT_BUILD_EXIT=$?
printf '%s\n' "$EXPERIMENT_BUILD_EXIT" > "$EXPERIMENT_OUTPUT/build-exit-code.txt"
if [ "$EXPERIMENT_BUILD_EXIT" -ne 0 ]; then exit "$EXPERIMENT_BUILD_EXIT"; fi
xcodebuild test-without-building "${EXPERIMENT_ARGS[@]}" \
    -resultBundlePath "$EXPERIMENT_OUTPUT/results.xcresult" > "$EXPERIMENT_OUTPUT/run.log" 2>&1
EXPERIMENT_EXIT=$?
printf '%s\n' "$EXPERIMENT_EXIT" > "$EXPERIMENT_OUTPUT/xcodebuild-exit-code.txt"
# Export evidence even when the added mode-contract assertions fails.
xcrun xcresulttool get test-results summary --path "$EXPERIMENT_OUTPUT/results.xcresult" \
    > "$EXPERIMENT_OUTPUT/summary.json" 2> "$EXPERIMENT_OUTPUT/summary-export-errors.log"
xcrun xcresulttool export attachments --path "$EXPERIMENT_OUTPUT/results.xcresult" \
    --output-path "$EXPERIMENT_OUTPUT/attachments" > "$EXPERIMENT_OUTPUT/attachment-export.log" 2>&1
exit "$EXPERIMENT_EXIT"
