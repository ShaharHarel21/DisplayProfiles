#!/bin/bash
# Builds DisplayProfiles.app (needed for launch-at-login and notifications)
set -e
swift build -c release
A=DisplayProfiles.app; rm -rf $A; mkdir -p $A/Contents/MacOS
cp .build/release/DisplayProfiles $A/Contents/MacOS/
cat > $A/Contents/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.local.DisplayProfiles</string>
<key>CFBundleName</key><string>DisplayProfiles</string>
<key>CFBundleExecutable</key><string>DisplayProfiles</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
P
codesign --force --sign - $A
echo "Built $A — run: open $A"
