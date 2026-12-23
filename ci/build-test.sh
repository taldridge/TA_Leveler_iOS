#!/bin/bash
# Build + unit-test the TA Leveler app on a GitHub macOS runner.
# Kept in-repo (not in the workflow YAML) so it can be edited
# without the workflows permission.
set -euo pipefail
# Mirror output to a log; on failure emit the tail as an
# annotation so it is visible without sign-in-gated logs.
exec > >(tee /tmp/ci.log) 2>&1
trap 'echo "::error::CI errors: $(grep -E "error:" /tmp/ci.log | head -20 | tr "\n" "|")"; echo "::error::CI tail: $(tail -25 /tmp/ci.log | tr "\n" "|")"' ERR
set -x

# The macos-15 image carries several Xcodes; the default (16.4)
# has no matching simulator runtime installed, which makes
# xcodebuild fail with exit 70 / placeholder destinations only.
# Select the newest installed Xcode, whose runtime the image
# does carry.
XCODE_APP="$(ls -d /Applications/Xcode_*.app 2>/dev/null | sort -V | tail -1 || true)"
if [ -n "$XCODE_APP" ]; then
  echo "Selecting $XCODE_APP"
  sudo xcode-select -s "$XCODE_APP/Contents/Developer" || true
fi
echo "::notice::$(xcodebuild -version | tr '\n' ' ')"
xcrun simctl list runtimes || true

python3 ci/make-icon.py
command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate

# Print the UDID of the newest available iPhone simulator, or
# nothing if the runner has no iPhone simulator device at all.
pick_udid() {
  xcrun simctl list devices available -j | python3 -c '
import sys, json
d = json.load(sys.stdin)
for runtime, devs in sorted(d.get("devices", {}).items(), reverse=True):
    if "iOS" not in runtime:
        continue
    for dev in devs:
        if dev.get("isAvailable") and dev["name"].startswith("iPhone"):
            print(dev["udid"]); sys.exit(0)
'
}

UDID="$(pick_udid || true)"

if [ -z "$UDID" ]; then
  # Runner images can ship Xcode with no iOS simulator runtime.
  # Downloading the runtime does NOT create a simulator device,
  # so create one explicitly afterwards if still none exists.
  echo "No iPhone simulator found; downloading iOS platform..."
  sudo xcodebuild -downloadPlatform iOS || xcodebuild -downloadPlatform iOS || true
  xcrun simctl list runtimes || true
  UDID="$(pick_udid || true)"
fi

if [ -z "$UDID" ]; then
  echo "Runtime present but no device; creating one..."
  read -r DEVICETYPE RUNTIME < <(xcrun simctl list -j | python3 -c '
import sys, json, re
d = json.load(sys.stdin)
runtimes = [r for r in d.get("runtimes", [])
            if r.get("isAvailable") and r["name"].startswith("iOS")]
if not runtimes:
    sys.exit(1)
def vkey(r):
    return tuple(int(x) for x in re.findall(r"\d+", r.get("version", r["name"])))
runtime = max(runtimes, key=vkey)
phones = [t for t in d.get("devicetypes", [])
          if t["name"].startswith("iPhone")]
if not phones:
    sys.exit(1)
def mkey(t):
    m = re.search(r"iPhone (\d+)", t["name"])
    return (int(m.group(1)) if m else 0, "Pro" in t["name"], t["name"])
phone = max(phones, key=mkey)
print(phone["identifier"], runtime["identifier"])
') || true
  if [ -n "${DEVICETYPE:-}" ] && [ -n "${RUNTIME:-}" ]; then
    echo "Creating simulator: $DEVICETYPE on $RUNTIME"
    UDID="$(xcrun simctl create "CI iPhone" "$DEVICETYPE" "$RUNTIME" || true)"
  fi
fi

xcrun simctl list devices available || true

if [ -z "$UDID" ]; then
  echo "::error::no iPhone simulator available after download/create"
  xcodebuild -project TALeveler.xcodeproj -scheme TALeveler -showdestinations || true
  exit 1
fi

echo "Using simulator $UDID"

xcodebuild test \
  -project TALeveler.xcodeproj \
  -scheme TALeveler \
  -destination "platform=iOS Simulator,id=$UDID" \
  CODE_SIGNING_ALLOWED=NO
