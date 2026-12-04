#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/AntigravityNeko.app"
CONTENTS="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

echo "[1/3] Compiling AntigravityNeko native Swift binary..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR/widget" "$RES_DIR/assets"

swiftc \
  -O \
  -framework Cocoa \
  -framework WebKit \
  -o "$MACOS_DIR/AntigravityNeko" \
  "$ROOT_DIR/macos/main.swift"

echo "[2/3] Bundling Info.plist, desktop shell, widget & pixel cat assets..."
cp "$ROOT_DIR/macos/Info.plist" "$CONTENTS/Info.plist"
cp "$ROOT_DIR/macos/desktop.html" "$RES_DIR/desktop.html"
cp "$ROOT_DIR/widget/pet.css" "$RES_DIR/widget/pet.css"
cp "$ROOT_DIR/widget/pet.js" "$RES_DIR/widget/pet.js"
cp "$ROOT_DIR/assets/skins.json" "$RES_DIR/assets/skins.json"
cp -R "$ROOT_DIR/assets/cats" "$RES_DIR/assets/cats"

echo "[3/3] Signing locally (ad-hoc) for smooth macOS launch..."
codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true

echo "Built: $APP_DIR"
