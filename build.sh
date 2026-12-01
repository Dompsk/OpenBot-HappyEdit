#!/usr/bin/env bash
set -euo pipefail

APP_NAME="OpenBotBar"
INSTALL_DIR="$HOME/Applications/${APP_NAME}.app"
PLIST_AGENT="$HOME/Library/LaunchAgents/local.dompsk.${APP_NAME}.plist"

echo "🔨 Compiling ${APP_NAME}..."
swiftc -O \
  -framework AppKit \
  -framework SwiftUI \
  -framework Combine \
  -lsqlite3 \
  main.swift -o "${APP_NAME}"

echo "📦 Installing to ${INSTALL_DIR}..."
killall "${APP_NAME}" 2>/dev/null || true
sleep 0.4

mkdir -p "${INSTALL_DIR}/Contents/MacOS"
cp "${APP_NAME}" "${INSTALL_DIR}/Contents/MacOS/${APP_NAME}"
cp Info.plist "${INSTALL_DIR}/Contents/Info.plist"
codesign --force --deep --sign - "${INSTALL_DIR}"

if [[ "${1:-}" == "--autostart" ]]; then
  echo "⚙️ Setting up LaunchAgent for auto-start..."
  mkdir -p "$HOME/Library/LaunchAgents"
  cat <<EOF > "${PLIST_AGENT}"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>local.dompsk.${APP_NAME}</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/open</string>
        <string>-a</string>
        <string>${INSTALL_DIR}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
EOF
fi

echo "🚀 Launching ${APP_NAME}..."
open "${INSTALL_DIR}"
echo "✅ Done!"
