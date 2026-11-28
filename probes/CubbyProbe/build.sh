#!/bin/zsh
# Builds CubbyProbe.app, signs it with the Apple Development identity, and
# installs it to ~/Applications (macOS 27 only honors the allow-list for apps
# in an Applications folder).
set -euo pipefail
cd "${0:A:h}"
APP=build/CubbyProbe.app
rm -rf build && mkdir -p $APP/Contents/MacOS
clang -fobjc-arc -O1 -mmacosx-version-min=27.0 -framework AppKit -framework ApplicationServices -framework Intents \
  main.m -o $APP/Contents/MacOS/CubbyProbe
cat > $APP/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.idrmido.cubby.probe</string>
  <key>CFBundleName</key><string>CubbyProbe</string>
  <key>CFBundleExecutable</key><string>CubbyProbe</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>LSUIElement</key><true/>
  <key>NSFocusStatusUsageDescription</key><string>CubbyProbe checks whether a Focus is on.</string>
  <key>LSMinimumSystemVersion</key><string>27.0</string>
</dict></plist>
PLIST
codesign --force --options runtime --sign "Apple Development" $APP
rm -rf ~/Applications/CubbyProbe.app
cp -R $APP ~/Applications/
codesign -dv ~/Applications/CubbyProbe.app 2>&1 | grep -E "Identifier|Authority=Apple Dev|TeamIdentifier"
