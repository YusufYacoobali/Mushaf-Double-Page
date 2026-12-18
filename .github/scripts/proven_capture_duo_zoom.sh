#!/usr/bin/env bash
# Capture real Flutter reader screenshots at min/max zoom. Xcode 27's AXe
# accessibility service times out in CI even though the app is running.
# Avoid AXe: seed app zoom while Runner is stopped, then require fresh rendered
# geometry at that zoom and cross-check the genuine screenshot before passing.
set -Eeuo pipefail
if [[ "$#" != 3 ]]; then echo "Usage: $0 <state> <min-percent> <max-percent>" >&2; exit 2; fi
LABEL="$1"
MIN="$2"
MAX="$3"
QA_PAGE="${READER_QA_PAGE:-4}"
UDID="$DUOCTL_UDID"
APP="ci-app/Runner.app"
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
DATA="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data)"
PREFS="$DATA/Library/Preferences/$BUNDLE_ID.plist"
mkdir -p screenshots

capture_at() {
  local percent="$1"
  local tag="$2"
  local name="screenshots/$LABEL-$tag-$percent"
  echo "$LABEL: configuring actual app zoom $percent%"
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  sleep 2
  python3 - "$PREFS" "$LABEL" "$percent" "$name-preference.txt" "$QA_PAGE" <<'PY'
import math
import os
import plistlib
import sys

path, posture, percent_str, evidence_path, page_str = sys.argv[1:]
percent = int(percent_str)
page = int(page_str)
assert 1 <= page <= 851
key = ("flutter.quran_single_page_scale"
       if posture in ("duo-folded", "duo-unfolded-portrait") else "flutter.quran_landscape_page_scale")
data = {}
if os.path.exists(path):
    with open(path, "rb") as f:
        data = plistlib.load(f)
data.update({
    key: percent / 100,
    "flutter.CurrentPage1_indopak_tajweed": page,
    "flutter.reader_controls_arrow_only": False,
    "flutter.review_prompt_rate_chosen": True,
})
with open(path, "wb") as f:
    plistlib.dump(data, f, fmt=plistlib.FMT_BINARY)
with open(path, "rb") as f:
    actual = plistlib.load(f)[key]
assert math.isclose(actual, percent / 100, abs_tol=1e-6)
with open(evidence_path, "w") as f:
    f.write(f"Real app SharedPreferences {key}={actual}; reader page={page}\n")
print(f"Verified on disk {key} = {actual}")
PY
  # Editing the plist file alone is NOT sufficient: iOS cfprefsd caches the
  # UserDefaults domain across Runner restarts. Update the live preference
  # service through simctl spawn (the same NSUserDefaults the Flutter plugin
  # reads), then verify that daemon's value before relaunching the app.
  local key value live mode launched_after
  if [[ "$LABEL" == "duo-folded" || "$LABEL" == "duo-unfolded-portrait" ]]; then
    key="flutter.quran_single_page_scale"
  else
    key="flutter.quran_landscape_page_scale"
  fi
  value="$(python3 -c 'import sys;print(int(sys.argv[1])/100)' "$percent")"
  if xcrun simctl spawn "$UDID" defaults write "$BUNDLE_ID" "$key" -float "$value"; then
    live="$(xcrun simctl spawn "$UDID" defaults read "$BUNDLE_ID" "$key")"
    echo "iOS NSUserDefaults daemon $key: $live" | tee -a "$name-preference.txt"
    python3 - "$live" "$value" <<'PY'
import math,sys
assert math.isclose(float(sys.argv[1]),float(sys.argv[2]),abs_tol=0.0001),sys.argv
PY
  else
    # Simulator versions without a working defaults tool must discard cached
    # preferences before the next Runner launch.
    echo "::warning::defaults write unavailable; invalidating cfprefsd cache"
    xcrun simctl spawn "$UDID" killall cfprefsd >/dev/null 2>&1 || true
  fi
  # Guest defaults can address a different user domain from the sandboxed app.
  # Always discard cached preferences and reapply the container values after
  # pending daemon writes stop. Rendered geometry below remains the proof.
  xcrun simctl spawn "$UDID" killall cfprefsd >/dev/null 2>&1 || true
  sleep 1
  python3 - "$PREFS" "$key" "$value" "$QA_PAGE" <<'PY'
import plistlib, sys
path, key, value, page = sys.argv[1:]
with open(path, 'rb') as f:
    data = plistlib.load(f)
data.update({key: float(value), 'flutter.CurrentPage1_indopak_tajweed': int(page),
             'flutter.reader_controls_arrow_only': False,
             'flutter.review_prompt_rate_chosen': True})
with open(path, 'wb') as f:
    plistlib.dump(data, f, fmt=plistlib.FMT_BINARY)
PY
  rm -f "$DATA/Documents/reader-geometry.json"
  launched_after="$(python3 -c 'import time; print(time.time())')"
  for n in 1 2 3; do
    if xcrun simctl launch "$UDID" "$BUNDLE_ID"; then break; fi
    sleep 5
  done
  sleep 5
  duoctl state > "$name-state.json"
  # Retain the actual screen even when posture/geometry validation fails.
  duoctl screenshot "$name.png"
  local source="$DATA/Documents/reader-geometry.json"
  local pair=()
  if [[ "$tag" == max ]]; then
    pair=(--before "screenshots/$LABEL-min-$MIN.layout.json")
  fi
  python3 .github/scripts/capture_reader_endpoint.py "$source" "$name.png" "$LABEL" "$percent" "$launched_after" \
    --page "$QA_PAGE" --state "$name-state.json" ${pair[@]+"${pair[@]}"} | tee "$name-verification.txt"
  if [[ "$tag" == max && ( "$LABEL" == duo-folded || "$LABEL" == duo-unfolded-wide ) ]]; then
    local phase=idle
    [[ "$LABEL" != duo-unfolded-wide ]] || phase=bottom
    duoctl state > "$name-$phase-state.json"
    python3 .github/scripts/capture_reader_endpoint.py "$source" "$name-$phase.png" "$LABEL" "$percent" "$launched_after" \
      --page "$QA_PAGE" --state "$name-$phase-state.json" --phase "$phase" --before "$name.layout.json" | tee "$name-$phase-verification.txt"
  fi
  echo "PASS: real $LABEL reader at $percent% ($name.png)" | tee -a "screenshots/$LABEL-result.txt"
}
echo "Running $LABEL at min=$MIN and max=$MAX"
capture_at "$MIN" min
capture_at "$MAX" max

# A bug in the previous CI runner reported both endpoints as a PASS while
# the captured PNGs were literally byte-identical (the original default zoom
# was still on screen). Reject this false-positive explicitly.
if cmp -s "screenshots/$LABEL-min-$MIN.png" "screenshots/$LABEL-max-$MAX.png"; then
  echo "::error::$LABEL: min and max screenshots are identical, so zoom was NOT verified"
  exit 1
fi
echo "PASS: $LABEL min $MIN% and max $MAX% generated distinct genuine screenshots"

# Keep each original geometry, including the independent inactivity check.
# The folded case also requires the real-input tour to pass on this same app.
if [[ "$LABEL" == duo-folded ]]; then
  python3 .github/scripts/folded_duo_interactions.py "$DATA/Documents/reader-geometry.json"
fi
