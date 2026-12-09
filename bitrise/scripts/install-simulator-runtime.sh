#!/usr/bin/env bash
# Usage: install-simulator-runtime.sh IOS_VERSION DESTINATION [DESTINATION ...]
# Installs the iOS simulator runtime IOS_VERSION (ex: 17.5) when the stack doesn't have it, then creates
# the simulator of each DESTINATION (ex: "platform=iOS Simulator,name=iPhone 15,OS=17.5") when it is missing.
set -euo pipefail

VERSION=$1
shift
RUNTIME_ID="com.apple.CoreSimulator.SimRuntime.iOS-${VERSION//./-}"

RUNTIMES=$(xcrun simctl list runtimes available)
if ! grep -qF "$RUNTIME_ID" <<< "$RUNTIMES"; then
    brew tap robotsandpencils/made
    brew install robotsandpencils/made/xcodes
    sudo xcodes runtimes install "iOS $VERSION"
fi

for DESTINATION in "$@"; do
    NAME=$(sed -E 's/.*name=([^,]+).*/\1/' <<< "$DESTINATION")
    DEVICES=$(xcrun simctl list devices available | awk -v header="-- iOS $VERSION --" '$0 == header {found=1; next} /^-- / {found=0} found')
    if grep -qF "    $NAME (" <<< "$DEVICES"; then
        continue
    fi
    DEVICE_TYPE=$(xcrun simctl list devicetypes | grep -F "$NAME (com.apple." | sed -E 's/.*\((com\.apple[^)]*)\)$/\1/')
    xcrun simctl create "$NAME" "$DEVICE_TYPE" "$RUNTIME_ID"
done

xcrun simctl list devices available | awk -v header="-- iOS $VERSION --" '$0 == header {found=1; print; next} /^-- / {found=0} found'
