#!/usr/bin/env bash
set -euo pipefail

PLUGIN_TARGET="$HOME/.gemini/config/plugins/antigravity-neko"
STATE_DIR="$HOME/.antigravity-neko"

echo "==> Stopping AntigravityNeko.app..."
pkill -x AntigravityNeko >/dev/null 2>&1 || true

echo "==> Removing Antigravity global hook plugin ($PLUGIN_TARGET)..."
rm -rf "$PLUGIN_TARGET"

echo "==> Cleaning temporary runtime state ($STATE_DIR)..."
rm -rf "$STATE_DIR"

echo "Uninstalled cleanly. Project source files remain untouched."
