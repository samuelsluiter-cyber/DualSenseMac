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
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>de</string>
        <string>fr</string>
    </array>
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
    <string>DualSenseMac records your voice while you press the controller's voice button and transcribes it locally on your Mac using Whisper.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>DualSenseMac connects to your DualSense or DualShock 4 controller via Bluetooth.</string>
    <key>NSAudioCaptureUsageDescription</key>
    <string>DualSenseMac captures game and system audio to stream live haptic feedback over USB-C (channels 3 &amp; 4) to your DualSense controller.</string>
</dict>
</plist>
EOF

# Localized macOS permission prompts (EN / DE / FR)
mkdir -p "$RESOURCES_DIR/en.lproj" "$RESOURCES_DIR/de.lproj" "$RESOURCES_DIR/fr.lproj"
cat > "$RESOURCES_DIR/en.lproj/InfoPlist.strings" << 'EOF'
"NSMicrophoneUsageDescription" = "DualSenseMac records your voice while you press the controller's voice button and transcribes it locally on your Mac using Whisper.";
"NSBluetoothAlwaysUsageDescription" = "DualSenseMac connects to your DualSense or DualShock 4 controller via Bluetooth.";
"NSAudioCaptureUsageDescription" = "DualSenseMac captures game and system audio to stream live haptic feedback over USB-C (channels 3 & 4) to your DualSense controller.";
EOF
cat > "$RESOURCES_DIR/de.lproj/InfoPlist.strings" << 'EOF'
"NSMicrophoneUsageDescription" = "DualSenseMac nimmt deine Stimme auf, solange du die Sprechen-Taste am Controller drückst, und wandelt sie lokal auf deinem Mac mit Whisper in Text um.";
"NSBluetoothAlwaysUsageDescription" = "DualSenseMac verbindet sich mit deinem DualSense- oder DualShock-4-Controller über Bluetooth.";
"NSAudioCaptureUsageDescription" = "DualSenseMac greift Spiel- und Systemaudio ab, um es live als Haptic Feedback über USB-C (Kanäle 3 & 4) an deinen DualSense-Controller zu senden.";
EOF
cat > "$RESOURCES_DIR/fr.lproj/InfoPlist.strings" << 'EOF'
"NSMicrophoneUsageDescription" = "DualSenseMac enregistre votre voix lorsque vous appuyez sur la touche vocale de la manette et la transcrit localement sur votre Mac avec Whisper.";
"NSBluetoothAlwaysUsageDescription" = "DualSenseMac se connecte à votre manette DualSense ou DualShock 4 en Bluetooth.";
"NSAudioCaptureUsageDescription" = "DualSenseMac capture l'audio des jeux et du système pour envoyer un retour haptique en direct par USB-C (canaux 3 et 4) à votre manette DualSense.";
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
