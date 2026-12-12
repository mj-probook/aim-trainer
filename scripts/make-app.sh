#!/bin/bash
# Builds a release binary and wraps it into AimTrainer.app in the repo root.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
app=AimTrainer.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/AimTrainer "$app/Contents/MacOS/AimTrainer"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>AimTrainer</string>
    <key>CFBundleIdentifier</key><string>local.aim-trainer</string>
    <key>CFBundleName</key><string>Aim Trainer</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
echo "Built $PWD/$app"
