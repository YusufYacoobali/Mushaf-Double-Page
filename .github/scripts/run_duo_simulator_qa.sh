#!/usr/bin/env bash
# A single fresh simulator. Fail the requested case, not an unrelated matrix.
set -Eeuo pipefail
mkdir -p screenshots/operations
APP=ci-app/Runner.app
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
UDID=""
STARTUP_READY=0
CASE="${READER_TEST_CASE:-layout}"
TARGET="${DUO_TARGET:-duo-smoke}"
PROFILE="${READER_CAPTURE_PROFILE:-smoke}"
export READER_QA_EDITION="${READER_QA_EDITION:-indopak_tajweed}"
# Match the unequal-width Shamarly pair used by the Samsung visual checks.
case "$READER_QA_EDITION" in
  indopak_tajweed) export READER_QA_PAGE=4 ;;
  madani_shamarly_15) export READER_QA_PAGE=8 ;;
  *) echo "Unknown Duo edition $READER_QA_EDITION" >&2; exit 2 ;;
esac
NEXT_PAGE=$((READER_QA_PAGE + 2))
# Exercise real folding without restarting the app between fixed-zoom frames.
if [[ "$CASE" == layout && "$PROFILE" == smoke ]]; then
  command -v xcodegen >/dev/null || brew install xcodegen
  bash .github/scripts/build_ipad_rotation_harness.sh
  # Compile the simulator control helper before CoreSimulator starts.
  PYTHONPATH=.github/scripts python3 -c "import duo_screen; duo_screen.native_tools()['helper_path']()"
  export READER_QA_SINGLE_ZOOM=100 READER_QA_SPREAD_ZOOM=100
fi
op() { local stage="$1" seconds="$2"; shift 2; python3 .github/scripts/ci_run.py --operation "$stage" --timeout "$seconds" --output screenshots/operations -- "$@"; }
display_state() {
  local name="$1"; shift
  python3 .github/scripts/ci_run.py --operation "$name" --timeout 185 --output screenshots/operations \
    --value-file "$STATE" -- python3 .github/scripts/duo_screen.py "$@"
}
cleanup() {
 local status=$?
 if [[ -n "${DATA:-}" && ! -f "${CACHE:-/nonexistent}/pages.json" ]]; then
  op asset-cache 90 python3 .github/scripts/reader_asset_cache.py export --data "$DATA" --prefs "$DATA/Library/Preferences/$BUNDLE_ID.plist" --cache "$CACHE" || true
 fi
 if [[ -n "$UDID" ]]; then
  if [[ "$status" -ne 0 && -f "${DATA:-}/Documents/reader-geometry.json" ]]; then
    cp "$DATA/Documents/reader-geometry.json" screenshots/last-geometry.json
  fi
  if [[ -n "${XC_PID:-}" ]]; then kill "$XC_PID" 2>/dev/null || true; fi
  if [[ -f screenshots/operations/panel.log ]]; then tail -30 screenshots/operations/panel.log; fi
  if [[ "$status" -ne 0 ]]; then bash .github/scripts/simulator_host_health.sh diagnose screenshots/host-health || true; fi
  op shutdown 45 xcrun simctl shutdown "$UDID" || true
  op delete 45 xcrun simctl delete "$UDID" || true
 fi
 return "$status"
}
trap cleanup EXIT
# On hosted Xcode 27 the device may be Booted while display services hang.
# Require responsive physical display evidence, not merely a state flag.
# Recover at most once with a NEW isolated Duo instead of restarting all QA.
CACHE="${READER_ASSET_CACHE:-$PWD/.ci/quran-pages}"
# Prime the host simulator services and record its actual runtime mount state.
bash .github/scripts/simulator_host_health.sh preflight screenshots/host-preflight || true
for attempt in 1 2; do
  echo "Starting Duo simulator attempt $attempt/2"
  DATA=""
  if ! python3 .github/scripts/ci_run.py --operation create --timeout 75 --output screenshots/operations --value-file screenshots/udid.txt -- xcrun simctl create "reader-$GITHUB_RUN_ID-$attempt" 'iPhone Duo' com.apple.CoreSimulator.SimRuntime.iOS-27-1; then
    continue
  fi
  UDID=$(tail -n 1 screenshots/udid.txt)
  export DUOCTL_UDID="$UDID"
  booted=0
  if op boot 90 xcrun simctl boot "$UDID"; then
    # Do not launch a GUI window or gate installation on duoctl here. The
    # proven v5 pipeline launched the real app first, then queried the lit
    # display. Device Hub startup competed for the same cold CoreSimulator.
    if ! op bootstatus 235 xcrun simctl bootstatus "$UDID" -b; then
      echo "::warning::Duo bootstatus slow; app installation will verify readiness"
    fi
    booted=1
  fi
  if [[ "$booted" == 1 ]]; then
    if op install 245 xcrun simctl install "$UDID" "$APP" &&
       python3 .github/scripts/ci_run.py --operation container --timeout 120 --output screenshots/operations --value-file screenshots/container.txt -- xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data; then
      DATA=$(tail -n 1 screenshots/container.txt)
      # The notification prompt can arrive after the first clear frame and
      # block the hinge service. Use the same disposable simulator setup as
      # the full visual suite, before starting the real reader.
      if command -v applesimutils >/dev/null; then
        op notification-preflight 120 applesimutils --byId "$UDID" --bundle "$BUNDLE_ID" --setPermissions notifications=NO
        op notification-boot 180 xcrun simctl bootstatus "$UDID" -b
      fi
      LAUNCHED_AFTER="$(date +%s)"
      if op seed 35 bash .github/scripts/seed_simulator_reading_page.sh "$UDID" "$BUNDLE_ID" "$DATA" &&
         op asset-cache 120 python3 .github/scripts/reader_asset_cache.py import --data "$DATA" --prefs "$DATA/Library/Preferences/$BUNDLE_ID.plist" --cache "$CACHE" &&
         op launch 90 xcrun simctl launch "$UDID" "$BUNDLE_ID"; then
        STARTUP_READY=1
        break
      fi
    fi
  fi
  echo "::warning::Duo startup attempt $attempt failed; discarding simulator"
  op shutdown 60 xcrun simctl shutdown "$UDID" || true
  op delete 60 xcrun simctl delete "$UDID" || true
  UDID=""
  if [[ "$attempt" == 1 ]]; then
    # Discarding the simulated device alone left the *same* blocked host
    # service in both previous attempts. Recover that service exactly once.
    bash .github/scripts/simulator_host_health.sh recover screenshots/host-recovery || true
  fi
done
if [[ "$STARTUP_READY" != 1 ]]; then
  echo "::error::Both isolated Duo startup attempts failed; see stage diagnostics"
  exit 1
fi
op download 540 python3 .github/scripts/reader_asset_cache.py wait --data "$DATA"
STATE=screenshots/duo-reader-start-state.json
if [[ "$CASE" == layout && "$PROFILE" == smoke ]]; then
  export DUO_GEOMETRY="$DATA/Documents/reader-geometry.json"
fi
display_state display-ready state
# Bind the XCTest driver to this newly created simulator only.
if [[ "$CASE" == layout && "$PROFILE" == smoke ]]; then
  xcodebuild test-without-building -project tools/ios_ui_qa/ReaderUIHarness.xcodeproj \
    -scheme ReaderVisualTests -derivedDataPath ui-build -destination "platform=iOS Simulator,id=$UDID" \
    -parallel-testing-enabled NO -only-testing:ReaderVisualTests/DuoInputTests/testInput \
    CODE_SIGNING_ALLOWED=NO >screenshots/operations/xc-screen.log 2>&1 &
  XC_PID=$!
  export DUO_STATE="$STATE"
  if DUO_XC_DIR=$(python3 .github/scripts/duo_screen.py ready); then
    export DUO_XC_DIR
  else
    status=$?
    tail -30 screenshots/operations/xc-screen.log
    [[ "$status" == 124 ]] || exit "$status"
    # Only the pre-capture handshake can fall back. A failed capture,
    # page assertion or screen mismatch must still fail the job.
    echo "::warning::XCTest startup timed out. Capturing the live cover with simctl."
    kill "$XC_PID" 2>/dev/null || true
    wait "$XC_PID" || true
    unset XC_PID DUO_XC_DIR
    display_state display-ready state
  fi
fi
export DUO_PERMISSION_DISPLAY
DUO_PERMISSION_DISPLAY="$(jq -er '.displayId' "$STATE")"
op permission 320 python3 .github/scripts/dismiss_duo_notification.py "$UDID" screenshots/permission
unset DUO_PERMISSION_DISPLAY
MODES="folded portrait landscape book"
if [[ "$TARGET" != duo-smoke ]]; then MODES="${TARGET#duo-}"; fi
for mode in $MODES; do
 if [[ "$mode" != folded && -n "${XC_PID:-}" ]]; then
   python3 .github/scripts/duo_screen.py finish
   wait "$XC_PID"
   unset XC_PID DUO_XC_DIR
 fi
 export READER_CASE="$mode"
 CAPTURE_AFTER=$LAUNCHED_AFTER
 if [[ "$mode" != folded ]]; then CAPTURE_AFTER=$(date +%s); fi
 STATE="screenshots/$mode-display.json"
 case "$mode" in
  folded)
   # A fresh Duo is normally closed. Avoid an unnecessary hinge transition
   # that previously hung the runner before the first actual screenshot.
   if ! python3 - <<'PY'
import json
s=json.load(open('screenshots/duo-reader-start-state.json'))
raise SystemExit(0 if s.get('activeScreen')=='cover' and float(s.get('hingeAngle',-1))<=15 else 1)
PY
   then display_state posture close --duration 1.5
   else cp screenshots/duo-reader-start-state.json "$STATE"; fi
   LABEL=duo-folded; MIN=70; EXPECT=single ;;
  portrait) display_state posture open --duration 1.5;
   if [[ $(jq -r .orientation "$STATE") != portrait ]]; then display_state rotation rotate portrait; fi; LABEL=duo-unfolded-portrait; MIN=70; EXPECT=single ;;
  landscape)
   if [[ "$TARGET" != duo-smoke ]]; then display_state posture open --duration 1.5; fi
   display_state rotation rotate landscape; LABEL=duo-unfolded-wide; MIN=60; EXPECT=spread ;;
  book) display_state posture half --duration 1.5;
   if [[ $(jq -r .orientation "$STATE") != landscape ]]; then display_state rotation rotate landscape; fi; LABEL=duo-half-open-book; MIN=60; EXPECT=dualScreenBook ;;
  *) echo "Unknown Duo target $TARGET" >&2; exit 2 ;;
 esac
 sleep 1
 if [[ "$CASE" == navigation || "$CASE" == zoom ]]; then
  op launch 90 python3 .github/scripts/simulator_reader_input.py capture "$UDID" "screenshots/$LABEL-launch.png" --layout-metadata "$DATA/Documents/reader-geometry.json" --expected-mode "$EXPECT"
 fi
 if [[ "$CASE" == layout || "$CASE" == all ]]; then
  if [[ "$PROFILE" == endpoints ]]; then
   bash .github/scripts/capture_duo_zoom.sh "$LABEL" "$MIN" 100
  elif [[ "$CASE" == layout ]]; then
   op screenshot 155 python3 .github/scripts/capture_reader_endpoint.py "$DATA/Documents/reader-geometry.json" \
     "screenshots/$LABEL-max-100.png" "$LABEL" 100 "$CAPTURE_AFTER" --page "$READER_QA_PAGE" --state "$STATE" --udid "$UDID"
  else
   bash .github/scripts/capture_duo_zoom.sh "$LABEL" 100 100
  fi
  if [[ "$mode" == book ]]; then
   SWIPE_AFTER="$(date +%s)"
   op gesture 165 python3 .github/scripts/record_book_swipe.py
   op screenshot 155 python3 .github/scripts/capture_reader_endpoint.py "$DATA/Documents/reader-geometry.json" \
     screenshots/duo-half-open-book-after-swipe.png "$LABEL" 100 "$SWIPE_AFTER" --page "$NEXT_PAGE" --state "$STATE" --udid "$UDID"
   op gesture 15 python3 - "$DATA/Documents/reader-geometry.json" "$DATA/Library/Preferences/$BUNDLE_ID.plist" "$NEXT_PAGE" <<'PY'
import json, os, plistlib, sys, time
edition = os.environ["READER_QA_EDITION"]
expected = int(sys.argv[3])
with open(sys.argv[1]) as stream:
    rendered = json.load(stream)
assert rendered["edition"] == edition and rendered["focusedPage"] == expected, rendered
for _ in range(10):
    with open(sys.argv[2], "rb") as stream:
        page = plistlib.load(stream).get(f"flutter.CurrentPage1_{edition}")
    if page == expected:
        break
    time.sleep(.3)
result = {"edition": edition, "expectedFocusedPage": expected, "observedFocusedPage": page}
with open("screenshots/duo-book-swipe-result.json", "w") as stream:
    json.dump(result, stream)
print(result)
assert page == expected, result
PY
  fi
 fi
 if [[ "$CASE" == navigation || "$CASE" == all ]]; then
  op navigation 100 python3 .github/scripts/duo_controls.py navigation "$UDID" "$DATA/Documents/reader-geometry.json" "screenshots/$LABEL-navigation"
 fi
 if [[ "$CASE" == zoom || "$CASE" == all ]]; then
  op zoom 400 python3 .github/scripts/duo_controls.py zoom "$UDID" "$DATA/Documents/reader-geometry.json" "screenshots/$LABEL-zoom"
 fi
 echo "PASS $LABEL $CASE" | tee -a screenshots/case-results.txt
done
if [[ -n "${XC_PID:-}" ]]; then
  python3 .github/scripts/duo_screen.py finish
  wait "$XC_PID"
  unset XC_PID
fi
op asset-cache 90 python3 .github/scripts/reader_asset_cache.py export --data "$DATA" --prefs "$DATA/Library/Preferences/$BUNDLE_ID.plist" --cache "$CACHE" || true
