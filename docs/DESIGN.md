# Antigravity Neko Architecture & Design

## 1. Design Goals

1. **Zero Token Overhead**: Never inject prompt instructions, skills, or MCP tool schemas into Antigravity's context window.
2. **Non-Invasive macOS Overlay**: Float cleanly over Antigravity's chat composer without modifying the Antigravity app bundle or breaking its macOS code signature.
3. **Exact Transcript Telemetry**: Display real `input_tokens + cache_read_tokens` per conversation and warn early at 80% context capacity.
4. **Native Bilingual UX**: Auto-detect English / 简体中文 from macOS system locale with instant two-way switching between the webview panel and the native context menu.

## 2. Key Technical Decisions

### 2.1 Native Swift `NSPanel` + `WKWebView` Overlay

- **Bundle footprint**: ~500 KB ARM64/Universal Swift 6 binary compiled directly via system `swiftc` with zero third-party packages.
- **Zero Chrome**: `LSUIElement = true` hides the Dock icon, and utility controls live inside a native right-click `NSMenu` on the cat so the macOS menu bar stays completely clean.
- **Dynamic Panel Sizing**: Uses a compact `280×200` panel during idle, hover, scruff-drag, and parachute descent (wide enough for full centered bilingual bubbles without edge clipping) and dynamically expands to `300×468` only while the retro pixel settings dialog is open.
- **Strict Window Containment**: Computes `antigravityWindowAppKitFrame() ∩ lockedScreen.visibleFrame` inset by `4px` and clamps the entire panel rectangle inside it. This allows free dragging and parachute drops anywhere inside Antigravity's active window while preventing cross-window escape, menu-bar overlap, or secondary-monitor seam flicker.
- **Flash-Free Space Switching**: Binds `collectionBehavior` strictly to `[.fullScreenAuxiliary]` when Antigravity-only mode is enabled, migrating only when Antigravity activates on another Space and leaving the panel parked on Antigravity's Space during trackpad Space swipes.

### 2.2 Passive Hook Protocol (Why `PreToolUse` Is Excluded)

Antigravity's `PreToolUse` hook expects a permission decision (`allow` / `ask` / `deny`). Subscribing to it from a cosmetic pet plugin would interfere with user tool approvals.

Instead, `plugin/hooks.json` hooks only passive lifecycle events (`SessionStart`, `PreInvocation`, `PostToolUse`, `PostInvocation`, `Stop`). `plugin/bin/notify-neko.py`:
- Tails only the last 64 KB of `transcriptPath` (< 5 ms) to extract the latest `PLANNER_RESPONSE` token metrics and model identifier.
- Atomically writes `~/.antigravity-neko/state.json` via temporary file + `os.replace`.
- Silently relaunches `AntigravityNeko.app` if Antigravity is running and the user did not manually quit the pet for the current Antigravity PID.
- Always prints `{}` to stdout.

Meanwhile, `AntigravityNeko.app` passively polls the active `transcript.jsonl` tail every 350 ms to surface mid-turn `tool_calls` and token ticks with zero latency.

### 2.3 Update-Safe Lifecycle Management

When Antigravity exits, `AntigravityNeko.app` immediately hides the panel and starts a 15-second grace window (`exitGraceSeconds = 15.0`). If Antigravity restarts quickly during an auto-update, the pet reconnects seamlessly; if Antigravity stays closed, the pet terminates cleanly.

### 2.4 Zero-Permission Click-Through & Physics

- `widget/pet.js` posts bounding boxes (`hitRects`) of the cat and open dialog over `window.webkit.messageHandlers.petBridge`.
- Swift checks `NSEvent.mouseLocation` at 30 Hz without requiring Accessibility or Screen Recording permissions, toggling `panel.ignoresMouseEvents` so all transparent pixels pass clicks straight through to Antigravity.
- Dragging runs at 60 Hz in AppKit screen coordinates while feeding horizontal velocity to JS for top-pivot `(50%, 8%)` damped pendulum swing. Releasing ≥ 55 px above the previous floor triggers a 60 Hz sinusoidal S-curve pixel parachute descent back to the composer baseline.

## 3. Pixel Asset Pipeline

`scripts/build_sprites.swift` and `scripts/build_drag_sprites.swift` provide reproducible Swift image pipelines using project-relative paths (`FileManager.default.currentDirectoryPath`) to generate all 10 transparent 36×38 (4× upscaled to 144×152) sprite frames per cat skin.
