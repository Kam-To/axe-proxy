#!/bin/zsh
set -euo pipefail
cd "${0:a:h:h}"

if (( $# != 1 )); then
  echo "Usage: scripts/install-fixture.zsh <booted-iOS-simulator-UUID>" >&2
  exit 2
fi
udid=${(U)1}
if [[ ! $udid =~ '^[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}$' ]]; then
  echo "Pass the UUID of a specific simulator from xcrun simctl list devices booted." >&2
  exit 2
fi
if ! xcrun simctl list devices booted | awk -v id="($udid)" '
  /^-- / { ios = ($2 == "iOS" && $3 + 0 >= 18); next }
  ios && NF > 1 && $(NF-1) == id && $NF == "(Booted)" { found = 1 }
  END { exit !found }
'; then
  echo "Expected a booted iOS 18+ simulator with UUID $udid." >&2
  exit 1
fi

bundle=local.axeproxy.FrameBench
app="$PWD/.build/fixtures/$udid/FrameBench.app"
mkdir -p "$app"
xcrun --sdk iphonesimulator swiftc -swift-version 6 -O -parse-as-library \
  -target "$(uname -m)-apple-ios18.0-simulator" \
  -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  Benchmarks/FrameBench/FrameBench.swift -o "$app/FrameBench"
cat > "$app/Info.plist" <<PLIST
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$bundle</string>
<key>CFBundleExecutable</key><string>FrameBench</string>
<key>CFBundleName</key><string>FrameBench</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>MinimumOSVersion</key><string>18.0</string>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UILaunchScreen</key><dict/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
xcrun simctl install "$udid" "$app"
echo "To remove the fixture, run xcrun simctl uninstall $udid $bundle"
xcrun simctl launch "$udid" "$bundle"
