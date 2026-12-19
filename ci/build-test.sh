#!/bin/bash
# Build + unit-test the TA Leveler app on a GitHub macOS runner.
# Kept in-repo (not in the workflow YAML) so it can be edited
# without the workflows permission.
set -euo pipefail

brew install xcodegen
xcodegen generate

# Runner images ship Xcode without an iOS simulator runtime.
# Install it if no iPhone simulator is available yet.
if ! xcrun simctl list devices available | grep -q "iPhone"; then
  echo "No iPhone simulator found; downloading iOS platform..."
  xcodebuild -downloadPlatform iOS || true
fi

xcrun simctl list devices available

# Pick the newest available iPhone simulator by UDID rather
# than guessing a model name the image may not have.
UDID=$(xcrun simctl list devices available -j | python3 -c '
import sys, json
d = json.load(sys.stdin)
for runtime, devs in sorted(d["devices"].items(), reverse=True):
    for dev in devs:
        if dev.get("isAvailable") and dev["name"].startswith("iPhone"):
            print(dev["udid"]); sys.exit(0)
sys.exit(1)
')
echo "Using simulator $UDID"

xcodebuild test \
  -project TALeveler.xcodeproj \
  -scheme TALeveler \
  -destination "platform=iOS Simulator,id=$UDID" \
  CODE_SIGNING_ALLOWED=NO
