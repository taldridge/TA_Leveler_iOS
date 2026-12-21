#!/bin/bash
# Archive + upload TA Leveler to TestFlight on a GitHub macOS
# runner. Kept in-repo (not in the workflow YAML) so it can be
# edited without the workflows permission, same as build-test.sh.
# The workflow's testflight job only checks out the repo, passes
# the four secrets as env vars, and runs this script.
set -euo pipefail
# Mirror output to a log; on failure emit the tail as an
# annotation so it is visible without sign-in-gated logs.
exec > >(tee /tmp/testflight.log) 2>&1
trap 'echo "::error::TestFlight errors: $(grep -iE "error:|failed|denied|no profiles|no devices" /tmp/testflight.log | tail -8 | tr "\n" "|")"' ERR
set -x

# Fail early, naming any missing secret (never its value).
for var in APPLE_TEAM_ID ASC_KEY_ID ASC_ISSUER_ID ASC_PRIVATE_KEY_BASE64; do
  if [ -z "${!var:-}" ]; then
    echo "::error::$var secret is not set"
    exit 1
  fi
done

# App Store Connect rejects uploads not built with Xcode 26+
# (since 2026-04-28); the macos-15 image defaults to Xcode 16.4
# but carries newer Xcodes, so select the newest installed.
XCODE_APP="$(ls -d /Applications/Xcode_*.app 2>/dev/null | sort -V | tail -1 || true)"
if [ -n "$XCODE_APP" ]; then
  echo "Selecting $XCODE_APP"
  sudo xcode-select -s "$XCODE_APP/Contents/Developer"
fi
echo "::notice::$(xcodebuild -version | tr '\n' ' ')"
XCODE_MAJOR="$(xcodebuild -version | sed -n 's/^Xcode \([0-9]*\).*/\1/p')"
if [ "${XCODE_MAJOR:-0}" -lt 26 ]; then
  echo "::error::Xcode ${XCODE_MAJOR:-?} selected; App Store Connect requires Xcode 26+"
  exit 1
fi

# The icon PNG is not committed (binary pushes unavailable);
# generate it in this fresh checkout or the asset catalog fails.
python3 ci/make-icon.py
test -s TALeveler/Assets.xcassets/AppIcon.appiconset/Icon-1024.png

command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate

# Install the App Store Connect API key where altool looks.
mkdir -p ~/private_keys
KEY_PATH="$HOME/private_keys/AuthKey_${ASC_KEY_ID}.p8"
printf '%s' "$ASC_PRIVATE_KEY_BASE64" | tr -d ' \t\r\n' \
  | base64 --decode > "$KEY_PATH"
chmod 600 "$KEY_PATH"
echo "::notice::decoded key bytes=$(wc -c < "$KEY_PATH" | tr -d " ") header=$(grep -c "BEGIN PRIVATE KEY" "$KEY_PATH" || true)"
grep -q "BEGIN PRIVATE KEY" "$KEY_PATH"

echo "::notice::secret lengths key_id=${#ASC_KEY_ID} issuer=${#ASC_ISSUER_ID} b64=${#ASC_PRIVATE_KEY_BASE64} team=${#APPLE_TEAM_ID}"
echo "::notice::secret fingerprints b64sha=$(printf %s "$ASC_PRIVATE_KEY_BASE64" | tr -d ' \t\r\n' | shasum -a 256 | cut -c1-12) keyidsha=$(printf %s "$ASC_KEY_ID" | shasum -a 256 | cut -c1-12) issuersha=$(printf %s "$ASC_ISSUER_ID" | shasum -a 256 | cut -c1-12)"
python3 ci/asc-preflight.py "$KEY_PATH" "$ASC_KEY_ID" "$ASC_ISSUER_ID"

# Build number from the run number so repeat uploads are not
# rejected as duplicates of build 1.
# Archive UNSIGNED, sign once at export. With automatic signing
# the archive step wants a development profile, which requires a
# registered device ("Your team has no devices..."); an App Store
# export needs no device. This app embeds no frameworks or
# extensions, so export-time signing covers everything.
xcodebuild archive \
  -project TALeveler.xcodeproj \
  -scheme TALeveler \
  -destination 'generic/platform=iOS' \
  -archivePath build/TALeveler.xcarchive \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}"

mkdir -p build
cat > build/ExportOptions.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>app-store-connect</string>
  <key>teamID</key>
  <string>${APPLE_TEAM_ID}</string>
  <key>destination</key>
  <string>upload</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>uploadSymbols</key>
  <true/>
</dict>
</plist>
EOF

xcodebuild -exportArchive \
  -archivePath build/TALeveler.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/export \
  -allowProvisioningUpdates \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
  -authenticationKeyPath "$KEY_PATH"

# destination=upload in ExportOptions makes -exportArchive
# upload directly; altool --upload-app is deprecated in Xcode 26.
echo "::notice::Upload to App Store Connect submitted"
