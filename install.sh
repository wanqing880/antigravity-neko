#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_TARGET="$HOME/.gemini/config/plugins/antigravity-neko"
STATE_DIR="$HOME/.antigravity-neko"

echo "==> [1/3] Checking macOS native app bundle..."
if [ ! -x "$ROOT_DIR/AntigravityNeko.app/Contents/MacOS/AntigravityNeko" ] || [ "${1:-}" = "--rebuild" ]; then
  bash "$ROOT_DIR/macos/build.sh"
else
  echo "    Using existing $ROOT_DIR/AntigravityNeko.app (pass --rebuild to recompile)"
fi

echo "==> [2/3] Installing Antigravity global hook plugin to $PLUGIN_TARGET..."
mkdir -p "$HOME/.gemini/config/plugins" "$STATE_DIR"
rm -rf "$PLUGIN_TARGET"
cp -R "$ROOT_DIR/plugin" "$PLUGIN_TARGET"
chmod +x "$PLUGIN_TARGET/bin/notify-neko.py"
printf "%s" "$ROOT_DIR/AntigravityNeko.app" > "$STATE_DIR/app_path.txt"

echo "==> [3/3] Launching AntigravityNeko.app..."
pkill -x AntigravityNeko >/dev/null 2>&1 || true
sleep 0.2
open "$ROOT_DIR/AntigravityNeko.app"

echo ""
echo "Antigravity Neko is ready!"
echo "- Zero Dock icon & zero menu bar icon: appears automatically while Antigravity is active."
echo "- Auto-detects English / 简体中文 from macOS system language (toggle anytime inside the panel or right-click menu)."
echo "- Right-click the cat anytime to snap back, toggle visibility/language, test rainbow glow, or quit."
echo "- Uninstall cleanly anytime: bash \"$ROOT_DIR/uninstall.sh\""
