# Antigravity Neko

**English** | [简体中文](./README.zh-CN.md)

A lightweight, **0-token** native macOS pixel-cat desktop pet perched on Google Antigravity's chat composer. Syncs live with Antigravity lifecycle hooks and exact transcript context usage, featuring 4 pixel cat skins, auto-detected bilingual UI (English / 简体中文), scruff-hold physics, and a retro pixel parachute.

![Antigravity Neko Demo](./assets/demo.gif)

## Why Antigravity Neko?

Antigravity's official extension panels live inside an isolated side pane or iframe and cannot float directly over the chat composer, while patching the Electron client breaks macOS code signing on every update.

**Antigravity Neko** solves this cleanly with two decoupled pieces:
1. A ~500 KB native **Swift 6 + AppKit `NSPanel` + `WKWebView`** transparent floating overlay (no Electron, Node, or Rust required).
2. A passive **Antigravity lifecycle hook plugin** (`hooks.json` + local Python script) that outputs `{}` on every event, consuming **0 prompt tokens**.

## Features

- **Zero Token Cost**: Ships only passive hooks (`SessionStart`, `PreInvocation`, `PostToolUse`, `PostInvocation`, `Stop`). No MCP tools, no injected skills, no prompt overhead, and never intercepts `PreToolUse` approval decisions.
- **Exact Context Monitoring**: Reads `input_tokens + cache_read_tokens` directly from the tail of the active session's `transcript.jsonl`, isolating counts per conversation and popping a pixel sweat-drop `/compact` warning at 80% usage.
- **Dual-State Pixel Outline**: Crisp black-outlined pixel cat while idle (grounded flat paws, subtle breathing, blinking, 45s idle nap); illuminates a hard-edge shimmering rainbow pixel outline when Antigravity thinks or runs tools.
- **4 Pixel Cat Skins & 3 Sizes**: Built-in **Snow** (white), **Ginger** (orange tabby), **Calico**, and **Tuxedo** (black), switchable between `S 56px` / `M 76px` / `L 104px`. Skin metadata is decoupled in `assets/skins.json`.
- **Scruff-Hold Physics & Pixel Parachute**: Dragging switches to a scruff-held dangling kitten loaf with 60fps top-pivot pendulum physics; releasing 55px+ above the composer pops open a retro coral-and-cream pixel parachute for a gentle S-curve touchdown. Movement is strictly contained inside Antigravity's current window and monitor, preventing accidental cross-monitor escapes.
- **Built-In Bilingual UI (English / 简体中文)**: Automatically matches your macOS system language on first launch (Chinese macOS launches in 简体中文; non-Chinese launches in English) and lets you switch anytime via the panel header or right-click menu.
- **Zero-Clutter macOS Integration**: No Dock icon (`LSUIElement=true`) and no top menu bar icon. Follows Antigravity's active Space without Space-swipe flicker, survives quick Antigravity self-update restarts with a 15-second grace window, auto-exits when Antigravity quits, and relaunches silently the next time Antigravity runs.

## Product Notes & How It Works

Before you install, here is how **Antigravity Neko** behaves in daily use:

- **Context usage appears after your first message in a session**: Because the plugin relies purely on passive Antigravity lifecycle hooks (0 token cost), switching to another historical conversation or opening a new tab will not display that conversation's context usage until you ask at least one question in it. As soon as you send a message, the exact `input_tokens + cache_read_tokens` bar and percentage sync immediately.
- **Only lives while Antigravity is running**: Zero Dock icon and zero macOS menu bar clutter. When Antigravity quits, the cat exits cleanly after a 15-second update-restart grace window and relaunches silently the next time Antigravity fires a hook.
- **Window-contained drag & pixel parachute**: You can pick up the cat by the scruff anywhere inside Antigravity's active window and drop it from high up to deploy the pixel parachute. Movement is strictly bounded inside Antigravity's current window and monitor, so it never leaks or flickers onto a secondary display.
- **Zero interference with approvals**: The plugin never hooks `PreToolUse` and never modifies your Antigravity app bundle or tool approval flow.

## Interactions

| Action | Behavior |
| :--- | :--- |
| **Hover** | Compact pixel tooltip showing live state and exact token usage |
| **Single Click** | Toggle retro pixel panel (exact context meter, 4 skins, 3 sizes, `Pet` button, `中/EN` switch) |
| **3× Rapid Click** | Happy bounce, blushing squint, floating pixel hearts, and cat-specific speech line |
| **Drag** | Pick up by the scruff anywhere inside Antigravity's window; release high to deploy the pixel parachute |
| **Right-Click** | Native menu to toggle Antigravity-only visibility, snap back to composer, switch language, test rainbow glow, or quit |

## Quick Install (macOS 13+)

Requires only Apple's built-in `swiftc` (Xcode Command Line Tools) and `python3`.

```bash
git clone https://github.com/wanqing880/antigravity-neko.git
cd antigravity-neko
bash ./install.sh
```

What `install.sh` does:
1. Compiles `AntigravityNeko.app` locally using `swiftc` (pass `--rebuild` anytime to recompile).
2. Installs the passive hook plugin into `~/.gemini/config/plugins/antigravity-neko/`.
3. Launches `AntigravityNeko.app` silently alongside Antigravity.

To uninstall cleanly (leaves your cloned source folder intact):

```bash
bash ./uninstall.sh
```

## Browser Playground

Want to preview skins, states, dark/light themes, or the pixel parachute in a browser without installing the desktop app?

```bash
python3 -m http.server 8765 --bind 127.0.0.1
# Open http://127.0.0.1:8765/
```

## Project Structure

```text
antigravity-neko/
├── README.md                 # English overview & installation guide
├── README.zh-CN.md           # 简体中文说明与安装文档
├── LICENSE                   # MIT License
├── install.sh / uninstall.sh # One-command macOS build, install, and clean uninstall
├── docs/DESIGN.md            # Architecture decisions & hook protocol details
├── macos/                    # Native Swift 6 + AppKit + WKWebView overlay shell
├── plugin/                   # Zero-token Antigravity global hook plugin
├── widget/                   # Standalone bilingual pixel-pet frontend (pet.js / pet.css)
├── assets/                   # skins.json, 4 cats × 10 transparent pixel sprites, demo.gif
├── demo/ & index.html        # Standalone local browser playground
└── scripts/                  # Reproducible Swift pixel sprite generation pipelines
```

## Adding Custom Skins

1. Place 10 same-sized transparent pixel PNG frames in `assets/cats/<skin-id>/`: `idle`, `blink`, `sleep`, `happy`, `error`, `work`, `work_alt`, `work_blink`, `drag_1`, `drag_2`.
2. Append an entry to `assets/skins.json` with `id`, `name`, `name_zh`, `tag`, `tag_zh`, `basePath`, `lines`, and `lines_zh`.
3. Run `bash ./install.sh --rebuild`.

## Known Boundaries

- Antigravity hooks fire when you send a message, run tools, or finish a turn; passively clicking another conversation in the sidebar without sending a message will not emit a hook until the first message or event in that session.
- To avoid interfering with Antigravity's tool-approval policy, this plugin intentionally does not hook `PreToolUse`; mid-turn tool states are read passively from the tail of `transcript.jsonl`.

## License

[MIT](./LICENSE)
