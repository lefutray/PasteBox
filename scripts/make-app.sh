#!/usr/bin/env bash
# Builds PasteBox.app in the repository root. Run on a Mac.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
APP=PasteBox.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/PasteBox" "$APP/Contents/MacOS/PasteBox"

# App icon: every size iconutil expects, scaled down from the 1024 px master (sips and iconutil ship with macOS).
# shortcut: a flat .icns, not a Liquid Glass .icon; compiling one with actool needs full Xcode.
ICONSET="$(mktemp -d)/PasteBox.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Icon/AppIcon-1024.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) Icon/AppIcon-1024.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/PasteBox.icns"
rm -rf "$(dirname "$ICONSET")"

# CFBundleIdentifier is a placeholder: change it to your own reverse-DNS id.
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>local.pastebox.app</string>
    <key>CFBundleName</key>
    <string>PasteBox</string>
    <key>CFBundleExecutable</key>
    <string>PasteBox</string>
    <key>CFBundleIconFile</key>
    <string>PasteBox</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
PLIST

# Lets the installed app find its clone ("Update PasteBox…") and tell whether it is current.
plutil -insert PasteBoxSourcePath -string "$PWD" "$APP/Contents/Info.plist"
plutil -insert PasteBoxCommit -string "$(git rev-parse HEAD)" "$APP/Contents/Info.plist"

# A stable signing identity keeps the Accessibility permission across rebuilds. Ad-hoc signing changes the app's
# identity on every build, so macOS asks for the permission again. See "Updating" in the README.
if security find-identity -p codesigning | grep -q '"PasteBox"'; then
    codesign --force --sign "PasteBox" "$APP"
else
    codesign --force --sign - "$APP"
fi
echo "Built $APP"
