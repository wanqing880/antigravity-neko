# Antigravity Neko（反重力像素猫）

[English](./README.md) | **简体中文**

一只贴在 Google Antigravity 聊天输入框右上角的轻量 macOS 原生像素猫桌宠。通过官方生命周期 Hook 实时联动思考状态与精确上下文用量，内置 4 套像素猫皮肤、中英双语自动适配、真实拎后颈摆动与像素降落伞飘落，全程 **0 token 消耗**。

![Antigravity Neko Demo](./assets/demo.gif)

## 为什么做这个方案

Antigravity 的官方插件界面运行在隔离的侧边栏或 iframe 中，无法直接悬浮在聊天输入框上方；直接改客户端 Electron 包又会破坏 macOS 签名且每次更新都会失效。

**Antigravity Neko** 采用完全解耦的两层结构：
1. 约 500 KB 的原生 **Swift 6 + AppKit `NSPanel` + `WKWebView`** 透明悬浮窗（不依赖 Electron、Node 或 Rust）。
2. 纯被动观测的 **Antigravity Hook 插件**（`hooks.json` + 本地 Python 脚本），每次事件均返回空 `{}`，**不注入任何提示词，不消耗任何上下文 token**。

## 核心特性

- **0 token 消耗**：插件仅订阅被动生命周期事件（`SessionStart`、`PreInvocation`、`PostToolUse`、`PostInvocation`、`Stop`），不挂载 MCP 工具，不注入 Skill/Rule，也绝不拦截 `PreToolUse` 权限审批。
- **精确上下文监控**：从当前对话 `transcript.jsonl` 尾部读取精确的 `input_tokens + cache_read_tokens`，不同对话自动隔离计数；占用达到 80% 时小猫额角冒汗并提醒发送 `/compact`。
- **双态像素描边**：待机时为干净纯黑描边像素猫（四脚稳踩输入框、呼吸、眨眼、超时打盹）；Antigravity 开始思考或调用工具时，点亮硬边彩虹像素流光并显示当前步骤。
- **四套像素皮肤与三档尺寸**：内置**小白**（Snow）、**大橘**（Ginger）、**三花**（Calico）、**奶牛**（Tuxedo）四套皮肤，支持 `小 56px` / `中 76px` / `大 104px` 切换，皮肤配置完全解耦在 `assets/skins.json`。
- **拎后颈物理拖拽与像素降落伞**：按住拖起时切为后颈被拎起、飞机耳压平、四爪扑腾的专属造型，并以后颈为支点做 60fps 钟摆摆动；在当前窗口内拎高 55px 以上松手会自动撑开复古像素降落伞 S 形慢速飘落。活动范围严格限制在当前 Antigravity 窗口和所在屏幕安全区内，绝不跨屏闪动或逃逸到副屏。
- **内置中英双语自动识别**：首次启动自动读取 macOS 系统语言（简体中文系统直接显示中文界面、中文气泡和中文右键菜单，英文系统显示英文），并可在像素面板右上角或右键菜单随时一键切换 `EN / 中`。
- **零存在感后台集成**：底部 Dock 栏与顶部菜单栏均无图标；默认仅在 Antigravity 前台显示且绑定其所在桌面空间，三指切屏零闪动；内置 15 秒更新重启宽限期，Antigravity 正常退出后自动结束，下次打开触发对话时静默拉起。

## 产品说明与使用须知

安装前可先了解 **Antigravity Neko** 的日常工作方式：

- **提问一次后才会显示当前对话的上下文用量**：由于插件采用纯被动 Hook 监听（保证 0 token 消耗），当你新建对话或点击左侧栏切换到另一个历史对话时，需要**先向 Antigravity 发送一个问题**，小猫才会立刻同步并显示该对话的精确上下文用量（`input_tokens + cache_read_tokens`）与窗口占比。
- **只在 Antigravity 运行时陪伴**：底部 Dock 栏和顶部菜单栏均无图标。Antigravity 退出后小猫会在 15 秒更新重启宽限期后自动结束，下次打开 Antigravity 并对话时自动静默拉起。
- **当前窗口内自由拖动与降落伞**：你可以在当前 Antigravity 窗口内任意拎起小猫拖拽，高空松手会自动撑开像素降落伞慢速飘落；活动范围严格限制在当前窗口和所在屏幕安全区内，绝不跨屏逃逸或副屏闪动。
- **不改客户端、不碰权限审批**：不侵入 Antigravity 应用包，也不拦截 `PreToolUse` 工具确认流程。

## 交互一览

| 操作 | 效果 |
| :--- | :--- |
| **鼠标悬停** | 居中弹出像素简报气泡，显示实时状态与精确上下文占比 |
| **鼠标单击** | 展开或收起复古像素面板（上下文进度条、换肤、调尺寸、摸头、切换中英文） |
| **快速连点 3 次** | 触发撒娇彩蛋：笑眼腮红、开心蹦跳、喷像素爱心与专属台词 |
| **按住拖拽** | 在当前 Antigravity 窗口内自由拎起移位，高空松手撑开像素降落伞慢速飘落 |
| **鼠标右键小猫** | 切换“仅在 Antigravity 前台显示”、归位到输入框附近、切换中英文、测试彩虹动效、退出 |

## 一键本地部署（macOS 13+）

仅依赖系统自带的 `swiftc`（Xcode Command Line Tools）与 `python3`，无需安装额外运行时。

```bash
git clone https://github.com/wanqing880/antigravity-neko.git
cd antigravity-neko
bash ./install.sh
```

脚本会自动完成三步：
1. 本地编译原生 `AntigravityNeko.app`（随时可加 `--rebuild` 强制重编译）。
2. 将零 token Hook 插件安装到 `~/.gemini/config/plugins/antigravity-neko/`。
3. 静默启动 `AntigravityNeko.app` 并跟随 Antigravity 显示。

干净卸载（不删除源码目录）：

```bash
bash ./uninstall.sh
```

## 浏览器原型预览

如果只想在浏览器里先试玩皮肤、状态、深浅色和像素降落伞，可直接启动静态服务：

```bash
python3 -m http.server 8765 --bind 127.0.0.1
# 浏览器打开 http://127.0.0.1:8765/
```

## 目录结构

```text
antigravity-neko/
├── README.md                 # 英文主页文档
├── README.zh-CN.md           # 简体中文说明文档
├── LICENSE                   # MIT 开源协议
├── install.sh / uninstall.sh # 本地一键编译部署与干净卸载脚本
├── docs/DESIGN.md            # 架构决策与 Hook 同步协议文档
├── macos/                    # Swift 6 + AppKit + WKWebView 原生悬浮壳源码与打包脚本
├── plugin/                   # Antigravity 零 token 全局 Hook 插件
├── widget/                   # 独立解耦的中英双语像素猫前端组件（pet.js / pet.css）
├── assets/                   # 皮肤配置 skins.json、4 只猫 × 10 帧像素图与演示动图 demo.gif
├── demo/ & index.html        # 本地浏览器原型预览画布
└── scripts/                  # 可复现的 Swift 像素精灵图生成管线
```

## 新增自定义皮肤

1. 在 `assets/cats/<skin-id>/` 下放入 10 帧同尺寸透明像素 PNG：`idle`、`blink`、`sleep`、`happy`、`error`、`work`、`work_alt`、`work_blink`、`drag_1`、`drag_2`。
2. 在 `assets/skins.json` 中追加配置（支持 `name` / `name_zh`、`tag` / `tag_zh`、`lines` / `lines_zh`）。
3. 重新执行 `bash ./install.sh --rebuild` 即刻生效。

## 已知边界

- Antigravity 的 Hook 在发消息、工具执行或本轮结束时触发，仅点击左侧栏切换历史对话而不发消息时不会推送事件；发出第一条消息的瞬间上下文会自动切为新对话并重算。
- 为绝对不干扰 Antigravity 的权限确认策略，插件不拦截 `PreToolUse`，而是通过被动监听 `transcript.jsonl` 尾部增量来实时展示工具状态。

## 开源协议

[MIT](./LICENSE)
