#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="DualSenseMac"
INSTALL_DIR="$HOME/Applications"
APP_BUNDLE="$INSTALL_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "==> 1/5 Unit-Tests ausführen..."
cd "$PROJECT_DIR"
swift test

echo "==> 2/5 Release-Binary bauen..."
swift build -c release
BINARY_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"

if [[ ! -f "$BINARY_PATH" ]]; then
  echo "Fehler: Binary nicht gefunden unter $BINARY_PATH"
  exit 1
fi

echo "==> 3/5 App-Icon generieren..."
TMP_ICON_DIR="$PROJECT_DIR/.build/icon-tmp"
mkdir -p "$TMP_ICON_DIR"
swift "$PROJECT_DIR/scripts/generate-icon.swift" "$TMP_ICON_DIR"
iconutil -c icns "$TMP_ICON_DIR/AppIcon.iconset" -o "$TMP_ICON_DIR/AppIcon.icns"

echo "==> 4/5 App-Bundle nach $APP_BUNDLE packen..."
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BINARY_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
cp "$TMP_ICON_DIR/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

cat > "$CONTENTS/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>de</string>
    <key>CFBundleDisplayName</key>
    <string>DualSenseMac</string>
    <key>CFBundleExecutable</key>
    <string>DualSenseMac</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>de.samuelsluiter.DualSenseMac</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>DualSenseMac</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.0.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSUIElement</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>DualSenseMac nimmt deine Stimme auf, solange du die Sprechen-Taste am Controller drückst, und wandelt sie lokal auf deinem Mac mit Whisper in Text um.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>DualSenseMac verbindet sich mit deinem DualSense- oder DualShock-4-Controller über Bluetooth.</string>
    <key>NSAudioCaptureUsageDescription</key>
    <string>DualSenseMac greift Spiel- und Systemaudio ab, um es live als Haptic Feedback über USB-C (Kanäle 3 &amp; 4) an deinen DualSense-Controller zu senden.</string>
</dict>
</plist>
EOF

echo "==> 5/5 Signieren & verifizieren..."
# Stabile Signatur (Apple Development), damit die Bedienungshilfen-Freigabe Rebuilds überlebt.
SIGN_ID="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}')"
if [[ -n "$SIGN_ID" ]]; then
  echo "    Signiere mit: $SIGN_ID"
  codesign --force --deep --sign "$SIGN_ID" "$APP_BUNDLE"
else
  echo "    Kein Entwickler-Zertifikat gefunden – Ad-hoc-Signatur (Bedienungshilfen ggf. nach jedem Build neu erlauben)"
  codesign --force --deep --sign - "$APP_BUNDLE"
fi
codesign --verify --deep --strict "$APP_BUNDLE"

echo "✅ Fertig! Installiert unter: $APP_BUNDLE"
