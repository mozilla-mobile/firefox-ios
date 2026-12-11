#!/usr/bin/env bash
# Usage: install-simulator-runtime.sh IOS_VERSION DESTINATION [DESTINATION ...]
# Installs the iOS simulator runtime IOS_VERSION (ex: 17.5) with xcodes (preinstalled on the stack) when missing.
# Then makes sure each DESTINATION (ex: "platform=iOS Simulator,name=iPhone 15,OS=17.5") matches exactly one simulator:
# it creates the missing ones and deletes the duplicates, because xcodebuild rejects a destination that matches several.
set -euo pipefail

VERSION=$1
shift
RUNTIME_ID="com.apple.CoreSimulator.SimRuntime.iOS-${VERSION//./-}"

list_devices() {
    xcrun simctl list devices available | awk -v header="-- iOS $VERSION --" '$0 == header {found=1; next} /^-- / {found=0} found'
}

device_ids() {
    list_devices | grep -F "    $1 (" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/' || true
}

RUNTIMES=$(xcrun simctl list runtimes available)
if ! grep -qF "$RUNTIME_ID" <<< "$RUNTIMES"; then
    sudo xcodes runtimes install "iOS $VERSION"
fi

# The runtime registers its default devices one after the other, after the install returns.
# Wait until the list stops changing so that they aren't mistaken for missing devices.
PREVIOUS=-1
for _ in $(seq 1 24); do
    COUNT=$(list_devices | wc -l)
    [ "$COUNT" -gt 0 ] && [ "$COUNT" -eq "$PREVIOUS" ] && break
    PREVIOUS=$COUNT
    sleep 5
done

for DESTINATION in "$@"; do
    NAME=$(sed -E 's/.*name=([^,]+).*/\1/' <<< "$DESTINATION")
    IDS=$(device_ids "$NAME")
    if [ -z "$IDS" ]; then
        DEVICE_TYPE=$(xcrun simctl list devicetypes | grep -F "$NAME (com.apple." | sed -E 's/.*\((com\.apple[^)]*)\)$/\1/')
        xcrun simctl create "$NAME" "$DEVICE_TYPE" "$RUNTIME_ID"
    else
        for ID in $(tail -n +2 <<< "$IDS"); do
            xcrun simctl delete "$ID"
        done
    fi
done

list_devices
