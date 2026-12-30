#!/bin/bash
# Builds Snip, installs it to ~/Applications/Snip.app and starts it at login.
set -e
cd "$(dirname "$0")"
APP="$HOME/Applications/Snip.app"
AGENT="$HOME/Library/LaunchAgents/com.snip.app.plist"

if ! xcode-select -p >/dev/null 2>&1; then
  echo "Apple's Command Line Tools aren't installed yet."
  echo "Run:  xcode-select --install"
  echo "Wait for it to finish, then run:  bash install.sh"
  exit 1
fi

echo "Building..."
swiftc Snip.swift -o Snip

mkdir -p "$APP/Contents/MacOS" "$HOME/Library/LaunchAgents"
cp Snip "$APP/Contents/MacOS/Snip"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.snip.app</string>
  <key>CFBundleName</key><string>Snip</string>
  <key>CFBundleExecutable</key><string>Snip</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP"

cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.snip.app</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/Snip</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><false/>
</dict></plist>
PLIST

launchctl bootout gui/$(id -u)/com.snip.app 2>/dev/null || true
launchctl bootstrap gui/$(id -u) "$AGENT"
tccutil reset ScreenCapture com.snip.app >/dev/null 2>&1 || true
launchctl kickstart -k gui/$(id -u)/com.snip.app
echo "Done. Look for the pencil in your menu bar, then follow Step 4 in the README to allow Screen Recording."
