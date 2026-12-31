#!/bin/bash
# Builds the two small apps into araclar/. They must be real .app bundles: macOS gives Bluetooth permission per bundle.
set -euo pipefail
cd "$(dirname "$0")/araclar"
paketle() {   # <name> <source>
  local app="$1.app"
  mkdir -p "$app/Contents/MacOS"
  swiftc -O "$2" -o "$app/Contents/MacOS/$1"
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.$1</string>
<key>CFBundleName</key><string>$1</string>
<key>CFBundleExecutable</key><string>$1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>NSBluetoothAlwaysUsageDescription</key><string>Finds the watch and sends it watch faces</string>
</dict></plist>
PLIST
  codesign --force --sign - "$app"
  echo "built araclar/$app"
}
paketle saat-masa masa.swift
paketle saat-kadran kadran.swift
