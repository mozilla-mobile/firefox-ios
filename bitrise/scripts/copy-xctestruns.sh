#!/usr/bin/env bash
# Usage: copy-xctestruns.sh SOURCE_PREFIX TARGET_PREFIX [SUFFIX ...]
# Copies $BITRISE_TEST_BUNDLE_PATH/SOURCE_PREFIX_*.xctestrun to $BITRISE_TEST_BUNDLE_PATH/TARGET_PREFIX-SUFFIX.xctestrun
# for each SUFFIX (or TARGET_PREFIX.xctestrun when there is none), so each test step gets its own heading in the
# Bitrise Tests tab. Empty suffixes are skipped. Does nothing when BITRISE_TEST_BUNDLE_PATH is not set.
set -euo pipefail
[ -z "${BITRISE_TEST_BUNDLE_PATH:-}" ] && exit 0

SOURCE_PREFIX=$1
TARGET_PREFIX=$2
shift 2

SOURCE=$(ls "$BITRISE_TEST_BUNDLE_PATH/${SOURCE_PREFIX}"_*.xctestrun 2>/dev/null | head -n 1)
if [ -z "$SOURCE" ]; then
    echo "No ${SOURCE_PREFIX}_*.xctestrun found in $BITRISE_TEST_BUNDLE_PATH" >&2
    exit 1
fi

SUFFIXES=()
for SUFFIX in "$@"; do
    [ -n "$SUFFIX" ] && SUFFIXES+=("-$SUFFIX")
done
[ ${#SUFFIXES[@]} -eq 0 ] && SUFFIXES=("")

for SUFFIX in "${SUFFIXES[@]}"; do
    cp "$SOURCE" "$BITRISE_TEST_BUNDLE_PATH/${TARGET_PREFIX}${SUFFIX}.xctestrun"
done
