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

# Ad-hoc-Signatur, damit macOS die App startet und „Beim Anmelden starten“ funktioniert.
codesign --force --deep --sign - "$APP"
echo "✓ Fertig: $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x ScanAgent 2>/dev/null || true
  rm -rf /Applications/ScanAgent.app
  cp -R "$APP" /Applications/
  open /Applications/ScanAgent.app
  echo "✓ Installiert und gestartet: /Applications/ScanAgent.app"
fi
