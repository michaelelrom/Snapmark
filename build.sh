#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

echo "Building Snapmark (release)…"
swift build -c release

APP="Snapmark.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp .build/release/Snapmark "$APP/Contents/MacOS/Snapmark"
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign - "$APP"

echo ""
echo "Built $APP"

# Keep the /Applications copy in sync so there's only ever one real place to launch from.
if [ -d "/Applications/Snapmark.app" ] || [ -w "/Applications" ]; then
    rm -rf "/Applications/Snapmark.app"
    cp -R "$APP" "/Applications/Snapmark.app"
    echo "Synced to /Applications/Snapmark.app"
    echo "Run it with: open /Applications/Snapmark.app"
else
    echo "Run it with: open $APP"
fi
echo "(First capture will prompt for Screen Recording permission in System Settings → Privacy & Security.)"
