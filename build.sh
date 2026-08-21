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

# Exactly one installed copy exists at a time — two bundles sharing the same
# CFBundleIdentifier confuses Launch Services/TCC about which one owns a
# permission grant. So this moves the build into /Applications rather than
# leaving a duplicate behind in the project folder.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister
if [ -d "/Applications/Snapmark.app" ] || [ -w "/Applications" ]; then
    "$LSREGISTER" -u "/Applications/Snapmark.app" >/dev/null 2>&1 || true
    rm -rf "/Applications/Snapmark.app"
    mv "$APP" "/Applications/Snapmark.app"
    "$LSREGISTER" -f "/Applications/Snapmark.app" >/dev/null 2>&1 || true
    echo "Moved to /Applications/Snapmark.app"
    echo "Run it with: open /Applications/Snapmark.app"
else
    echo "Run it with: open $APP"
fi
echo "(First capture will prompt for Screen Recording permission in System Settings → Privacy & Security.)"
