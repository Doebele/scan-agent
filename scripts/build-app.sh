#!/bin/bash
# Baut ScanAgent.app und legt sie in ./build ab.
# Aufruf im Terminal im Projektordner:  ./scripts/build-app.sh
# Mit --install wird die App zusätzlich nach /Applications kopiert und gestartet.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/ScanAgent.app"
echo "→ Kompiliere (Release) …"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/ScanAgent"

echo "→ Baue App-Paket …"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ScanAgent"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Übersetzungen (de, en, fr)
cp -R Resources/*.lproj "$APP/Contents/Resources/"

# App-Icon aus Resources/AppIcon.png (1024×1024) erzeugen
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc-Signatur, damit macOS die App startet und „Beim Anmelden starten“ funktioniert.
codesign --force --deep --sign - "$APP"
echo "✓ Fertig: $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x ScanAgent 2>/dev/null && sleep 2 || true
  rm -rf /Applications/ScanAgent.app
  cp -R "$APP" /Applications/
  open /Applications/ScanAgent.app
  echo "✓ Installiert und gestartet: /Applications/ScanAgent.app"
fi
