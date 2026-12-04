#!/bin/bash
# Builds DisplayProfiles.app (needed for launch-at-login and notifications) and a .dmg for GitHub Releases.
# Usage: ./build_app.sh <version>     e.g. ./build_app.sh 1.0.1
# Optional: SIGN_IDENTITY="Developer ID Application: …" to sign with a Developer ID and timestamp.
# When it is unset, the app is ad-hoc signed, as before.
set -e
VERSION="${1:?usage: ./build_app.sh 1.2.0}"
swift build -c release --arch arm64 --arch x86_64
BIN=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/DisplayProfiles
A=DisplayProfiles.app; rm -rf "$A"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
cp "$BIN" "$A/Contents/MacOS/"
cp Resources/AppIcon.icns "$A/Contents/Resources/"   # made by: swift scripts/make-icon.swift
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.shaharharel21.DisplayProfiles</string>
<key>CFBundleName</key><string>DisplayProfiles</string>
<key>CFBundleDisplayName</key><string>DisplayProfiles</string>
<key>CFBundleExecutable</key><string>DisplayProfiles</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
P
# leftover resource-fork xattrs make codesign fail
xattr -cr "$A" 2>/dev/null || true
SIGN_ID="${SIGN_IDENTITY:--}"
if [ "$SIGN_ID" = "-" ]; then
  codesign --force --sign - "$A"
else
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$A"
fi
# a disk image with the app beside a link to Applications, so installing is one drag;
# one stable name, so releases/latest/download/DisplayProfiles.dmg always points at the newest build
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$A" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
DMG=DisplayProfiles.dmg
hdiutil create -volname "DisplayProfiles $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
if [ "$SIGN_ID" != "-" ]; then
  codesign --force --timestamp --sign "$SIGN_ID" "$DMG"
fi
echo "Built $A $VERSION and $DMG — run: open $A"
