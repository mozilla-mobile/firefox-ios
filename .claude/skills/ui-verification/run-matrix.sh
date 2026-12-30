#!/bin/bash
# Runs ui-verification flows on dedicated, throwaway simulators, one per matrix row.
#
# Usage:
#   run-matrix.sh --app <Fennec.app> --matrix <matrix.tsv> --flows <dir> --out <dir> --run-id <id> [--jobs 3]
#
# Start URLs are passed as FIREFOX_OPEN_URL:<url> launch arguments. Builds without the argument
# aren't supported.
#
# matrix.tsv (tab separated, '#' lines ignored):
#   row  device_type_id  runtime_id  screens(comma separated)
#
# <flows>/<screen>.flow:
#   # start: deep-link:<path> | url:<http(s) url> | none
#   # ready: <label or id>      an element that shows the start location has loaded and is the right one
#   # launch: <arg> ...         extra launch arguments, e.g. fixtures: FIREFOX_LOAD_DB_NAMED:<file in test-fixtures>
#   <axe batch step>            e.g. tap --label 'Clear History', sleep 1
#   screenshot <label>          capture the current state
#   ready <label or id>         wait (25 s at most) until the element is on screen; fails the capture if not
#   axe <command ...>           standalone axe command (e.g. hinge); --udid is appended
#
# Writes screenshots to <out>, per-row logs to <out>/logs, created UDIDs to <out>/simulators.txt,
# and one line per capture to <out>/results.tsv: row screen status file note.

set -uo pipefail

JOBS=3
APP="" MATRIX="" FLOWS="" OUT="" RUN_ID=""

while [ $# -gt 0 ]; do
    case "$1" in
        --app) APP="$2"; shift 2 ;;
        --matrix) MATRIX="$2"; shift 2 ;;
        --flows) FLOWS="$2"; shift 2 ;;
        --out) OUT="$2"; shift 2 ;;
        --run-id) RUN_ID="$2"; shift 2 ;;
        --jobs) JOBS="$2"; shift 2 ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done

for v in APP MATRIX FLOWS OUT RUN_ID; do
    if [ -z "${!v}" ]; then echo "Missing --$(echo "$v" | tr 'A-Z_' 'a-z-')" >&2; exit 2; fi
done
command -v axe >/dev/null || { echo "axe is not installed (brew install cameroncooke/axe/axe)" >&2; exit 2; }
if ! grep -rqaF "FIREFOX_OPEN_URL:" "$APP" 2>/dev/null; then
    echo "$APP has no FIREFOX_OPEN_URL launch argument; build from a checkout that includes it" >&2; exit 2
fi

mkdir -p "$OUT/logs"
SIMS="$OUT/simulators.txt"
RESULTS="$OUT/results.tsv"
touch "$SIMS" "$RESULTS"

BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
SCHEME=$(/usr/libexec/PlistBuddy -c "Print :MozInternalURLScheme" "$APP/Info.plist" 2>/dev/null || echo firefox)
LAUNCH_ARGS=(FIREFOX_TEST FIREFOX_SKIP_INTRO FIREFOX_SKIP_WHATS_NEW FIREFOX_SKIP_ETP_COVER_SHEET FIREFOX_SKIP_CONTEXTUAL_HINTS
             FIREFOX_SKIP_TERMS_OF_USE SKIP_DEFAULT_BROWSER_ONBOARDING SKIP_APPLE_INTELLIGENCE FIREFOX_CLEAR_PROFILE)

screenshot() { axe screenshot --output "$1" --udid "$2" >/dev/null 2>&1; }

# result <row> <screen> <status> <file> <note>
result() { printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" >> "$RESULTS"; }

cleanup() {
    trap - EXIT INT TERM
    local pids
    pids=$(jobs -p)
    [ -n "$pids" ] && kill $pids 2>/dev/null
    wait 2>/dev/null
    while read -r udid; do
        [ -z "$udid" ] && continue
        xcrun simctl shutdown "$udid" >/dev/null 2>&1
        xcrun simctl delete "$udid" >/dev/null 2>&1
    done < "$SIMS"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

flow_header() { sed -n "s/^# $2: *//p" "$1" | head -1; }

flow_body() { grep -v '^#' "$1" | sed '/^[[:space:]]*$/d'; }

# on_screen <udid> <text>: some element's label, identifier or value contains <text>. Cells often
# combine several texts in one label (e.g. "france24.com, https://france24.com/").
on_screen() {
    # Read the whole tree first: with pipefail, grep -q exiting early fails describe-ui with SIGPIPE.
    local tree
    tree=$(axe describe-ui --udid "$1" 2>/dev/null) || return 1
    printf '%s\n' "$tree" | grep -E '"(AXLabel|AXUniqueId|AXValue)" : "' | grep -F -- "$2" >/dev/null
}

# wait_ready <udid> <label or id>: waits up to 25 s for the element (a busy Mac can take more than 10).
wait_ready() {
    local deadline=$(( $(date +%s) + 25 ))
    while [ "$(date +%s)" -lt "$deadline" ]; do
        on_screen "$1" "$2" && return 0
        sleep 0.3
    done
    return 1
}

# start_url <start>: the URL that reaches the start location, if any.
start_url() {
    case "$1" in
        deep-link:*) echo "$SCHEME://deep-link?url=${1#deep-link:}" ;;
        url:*)
            local encoded
            encoded=$(printf '%s' "${1#url:}" | perl -pe 's/([^A-Za-z0-9_.~-])/sprintf("%%%02X", ord($1))/ge')
            echo "$SCHEME://open-url?url=$encoded" ;;
    esac
    return 0
}

# Runs a flow's steps in order, batching consecutive axe steps. `screenshot <label>` lines capture to
# "<prefix>-<label>.png". `ready <label>` waits for an element. Returns non-zero on the first failing step.
run_steps() {
    local udid="$1" flow="$2" prefix="$3"
    local batch=() line
    flush() {
        [ ${#batch[@]} -eq 0 ] && return 0
        local args=() s
        for s in "${batch[@]}"; do args+=(--step "$s"); done
        batch=()
        axe batch --udid "$udid" "${args[@]}"
    }
    while IFS= read -r line; do
        case "$line" in
            "screenshot "*)
                flush || return 1
                local file="$prefix-${line#screenshot }.png"
                screenshot "$file" "$udid" || return 1
                CAPTURED+=("$file") ;;
            "ready "*)
                flush || return 1
                wait_ready "$udid" "${line#ready }" || { echo "never showed '${line#ready }'"; return 1; } ;;
            "axe "*)
                flush || return 1
                eval "axe ${line#axe } --udid \"\$udid\"" || return 1 ;;
            *) batch+=("$line") ;;
        esac
    done < <(flow_body "$flow")
    flush
}

run_screen() {
    local row="$1" udid="$2" screen="$3" base="$4"
    local flow="$FLOWS/$screen.flow" prefix="$OUT/$base-$screen"
    if [ ! -f "$flow" ]; then result "$row" "$screen" failed "-" "missing flow file"; return; fi
    local start ready extra url
    start=$(flow_header "$flow" start)
    ready=$(flow_header "$flow" ready)
    extra=$(flow_header "$flow" launch)
    url=$(start_url "$start")

    local args=() a
    for a in "${LAUNCH_ARGS[@]}"; do
        # Loading fixtures together with a cleared profile is a fatalError in UITestAppDelegate.
        if [ "$a" = "FIREFOX_CLEAR_PROFILE" ] && [[ "$extra" == *_NAMED:* ]]; then continue; fi
        args+=("$a")
    done
    for a in $extra; do args+=("$a"); done
    [ -n "$url" ] && args+=("FIREFOX_OPEN_URL:$url")

    xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1
    if [[ "$extra" == *_NAMED:* ]]; then
        # Without a cleared profile, start each fixture screen from a fresh install.
        xcrun simctl uninstall "$udid" "$BUNDLE_ID" >/dev/null 2>&1
        xcrun simctl install "$udid" "$APP" || { result "$row" "$screen" failed "-" "install failed"; return; }
    fi
    xcrun simctl launch "$udid" "$BUNDLE_ID" "${args[@]}" >/dev/null || {
        result "$row" "$screen" failed "-" "launch failed"; return; }
    if [ -n "$ready" ]; then
        if ! wait_ready "$udid" "$ready"; then
            # A screenshot of what was showing instead.
            screenshot "$prefix-not-ready.png" "$udid"
            result "$row" "$screen" failed "$prefix-not-ready.png" "never showed '$ready'"; return
        fi
        sleep 0.5
    else
        sleep 4
    fi

    CAPTURED=()
    if ! run_steps "$udid" "$flow" "$prefix"; then
        result "$row" "$screen" failed "-" "step failed"; return
    fi
    if [ ${#CAPTURED[@]} -eq 0 ]; then
        screenshot "$prefix.png" "$udid" && CAPTURED+=("$prefix.png")
    fi
    if [ ${#CAPTURED[@]} -eq 0 ]; then result "$row" "$screen" failed "-" "screenshot failed"; return; fi
    local f
    for f in "${CAPTURED[@]}"; do result "$row" "$screen" ok "$f" "-"; done
}

run_row() {
    local row="$1" device="$2" runtime="$3" screens="$4"
    local short=${device##*.} os=${runtime##*.}
    local base="$row-$short-$os" udid screen

    udid=$(xcrun simctl create "$RUN_ID-$row-$short" "$device" "$runtime") || {
        result "$row" "-" failed "-" "simctl create failed"; return; }
    echo "$udid" >> "$SIMS"
    xcrun simctl bootstatus "$udid" -b >/dev/null || { result "$row" "-" failed "-" "boot failed"; return; }
    xcrun simctl install "$udid" "$APP" || { result "$row" "-" failed "-" "install failed"; return; }

    IFS=',' read -ra list <<< "$screens"
    for screen in "${list[@]}"; do
        run_screen "$row" "$udid" "$screen" "$base"
    done

    xcrun simctl shutdown "$udid" >/dev/null 2>&1
    xcrun simctl delete "$udid" >/dev/null 2>&1
}

while IFS=$'\t' read -r row device runtime screens; do
    [ -z "$row" ] && continue
    [[ "$row" == \#* ]] && continue
    while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do sleep 1; done
    run_row "$row" "$device" "$runtime" "$screens" > "$OUT/logs/$row.log" 2>&1 &
done < "$MATRIX"

wait
cat "$RESULTS"
