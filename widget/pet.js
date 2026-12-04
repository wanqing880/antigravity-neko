/**
 * Antigravity Neko — Standalone Bilingual Pixel Desktop Pet Widget (EN / 简体中文)
 *
 * Portable across browser playground and macOS native WKWebView shell.
 * Auto-detects system locale (Chinese macOS -> zh, otherwise -> en) with one-click EN/中 switching.
 */

(function (global) {
  "use strict";

  const STORAGE_KEY = "antigravity_neko_prefs_v1";
  const SIZE_OPTIONS = [
    { id: "sm", px: 56 },
    { id: "md", px: 76 },
    { id: "lg", px: 104 },
  ];

  // Known context window sizes by normalized model prefix (unknown models degrade to exact token count only)
  const MODEL_WINDOWS = {
    "gemini-4": 1000000,
    "gemini-3": 1000000,
    "gemini-2.5": 1000000,
    "gemini-2": 1000000,
    "claude-sonnet": 200000,
    "claude-opus": 200000,
  };

  const I18N = {
    en: {
      ariaRegion: "Antigravity Neko desktop pixel pet",
      ariaDialog: "Antigravity Neko settings and context panel",
      ariaSprite: "Pixel cat",
      petBtn: "Pet",
      petTitle: "Give headpats",
      langBtn: "中",
      langTitle: "Switch to 简体中文",
      closeTitle: "Close",
      ctxLabel: "Context Usage",
      skinLabel: "Cat Skin",
      sizeLabel: "Pet Size",
      sizes: { 56: "S 56", 76: "M 76", 104: "L 104" },
      hint: "Drag · Hover stats · 3× click to pet",
      ctxAlert: "Context high — consider running /compact",
      ctxWarnBubble: "Context is getting full! Try /compact meow",
      errorBubble: "Meow! Something hit an error",
      exactLabel: "Exact",
      breakdown: (inp, cache) => `In ${inp} · Cache ${cache}`,
      output: (out) => `Out ${out}`,
      states: {
        idle: "Idle",
        thinking: "Thinking",
        tool_use: "Working",
        done: "Done",
        error: "Error",
        sleep: "Zzz",
      },
      badgeThinking: "Thinking…",
      badgeWorking: "Working",
      toolPrefix: (t) => `Work · ${t}`,
      tools: {
        read: "Read file",
        edit: "Edit code",
        command: "Run cmd",
        search: "Search",
        browser: "Browser",
        subagent: "Subagent",
        mcp: "MCP tool",
        work: "Working",
      },
      dragLandLines: [
        "Hey, not by the scruff~",
        "Instant loaf shutdown mode...",
        "Put me down meow!",
        "My scruff is all stretched out!",
      ],
      parachuteLandLines: [
        "Soft landing! Back to coding ♡",
        "Pixel parachute works every time!",
        "Wheee~ smooth touchdown meow",
        "Back on the composer!",
      ],
    },
    zh: {
      ariaRegion: "Antigravity Neko 桌面像素猫",
      ariaDialog: "像素猫设置与上下文面板",
      ariaSprite: "像素小猫",
      petBtn: "摸头",
      petTitle: "摸摸头",
      langBtn: "EN",
      langTitle: "Switch to English",
      closeTitle: "关闭",
      ctxLabel: "上下文用量",
      skinLabel: "切换皮肤",
      sizeLabel: "尺寸大小",
      sizes: { 56: "小 56", 76: "中 76", 104: "大 104" },
      hint: "拖拽移位 · 悬停看简报 · 连点 3 次撒娇",
      ctxAlert: "上下文偏高，建议发送 /compact",
      ctxWarnBubble: "上下文快满啦，建议 /compact 喵",
      errorBubble: "喵！运行出错了",
      exactLabel: "精确数",
      breakdown: (inp, cache) => `新输入 ${inp} · 缓存 ${cache}`,
      output: (out) => `输出 ${out}`,
      states: {
        idle: "待机中",
        thinking: "思考中",
        tool_use: "干活中",
        done: "完成啦",
        error: "出错了",
        sleep: "打盹中",
      },
      badgeThinking: "思考…",
      badgeWorking: "运行中",
      toolPrefix: (t) => `干活 · ${t}`,
      tools: {
        read: "读文件",
        edit: "改代码",
        command: "跑命令",
        search: "搜资料",
        browser: "看网页",
        subagent: "派助手",
        mcp: "调插件",
        work: "干活中",
      },
      dragLandLines: [
        "别拎我后颈喵…",
        "呜…瞬间乖巧关机了",
        "放我下来啦！",
        "后颈皮都被拎松了喵",
      ],
      parachuteLandLines: [
        "安全降落，继续写代码喵 ♡",
        "像素降落伞真好用！",
        "呜呼~ 慢悠悠飘下来啦",
        "稳稳踩回输入框喵",
      ],
    },
  };

  function detectDefaultLang() {
    const injected = typeof global.__AGY_LANG__ === "string" ? global.__AGY_LANG__ : "";
    if (injected.toLowerCase().startsWith("zh")) return "zh";
    if (injected.toLowerCase().startsWith("en")) return "en";
    const nav = (global.navigator && (global.navigator.language || global.navigator.userLanguage)) || "en";
    return /^zh/i.test(nav) ? "zh" : "en";
  }

  function normalizeToolKey(raw) {
    if (!raw) return "";
    const lower = String(raw).toLowerCase();
    if (["read", "edit", "command", "search", "browser", "subagent", "mcp", "work"].includes(lower)) {
      return lower;
    }
    if (lower.includes("read") || lower.includes("view") || lower.includes("list")) return "read";
    if (lower.includes("edit") || lower.includes("write")) return "edit";
    if (lower.includes("command") || lower.includes("shell") || lower.includes("exec")) return "command";
    if (lower.includes("search") || lower.includes("grep") || lower.includes("find")) return "search";
    if (lower.includes("browser")) return "browser";
    if (lower.includes("subagent")) return "subagent";
    if (lower.includes("mcp")) return "mcp";
    return raw;
  }

  // 30x22 crisp retro pixel parachute canopy (coral & warm cream stripes + 4 stepped pixel cords)
  const PIXEL_PARACHUTE_SVG = `
    <svg viewBox="0 0 30 22" shape-rendering="crispEdges" aria-hidden="true">
      <rect x="10" y="0" width="10" height="1" fill="#121218"/>
      <rect x="7" y="1" width="3" height="1" fill="#121218"/>
      <rect x="20" y="1" width="3" height="1" fill="#121218"/>
      <rect x="5" y="2" width="2" height="1" fill="#121218"/>
      <rect x="23" y="2" width="2" height="1" fill="#121218"/>
      <rect x="4" y="3" width="1" height="1" fill="#121218"/>
      <rect x="25" y="3" width="1" height="1" fill="#121218"/>
      <rect x="3" y="4" width="1" height="1" fill="#121218"/>
      <rect x="26" y="4" width="1" height="1" fill="#121218"/>
      <rect x="2" y="5" width="1" height="2" fill="#121218"/>
      <rect x="27" y="5" width="1" height="2" fill="#121218"/>
      <rect x="1" y="7" width="1" height="4" fill="#121218"/>
      <rect x="28" y="7" width="1" height="4" fill="#121218"/>
      <rect x="10" y="1" width="10" height="1" fill="#ff7373"/>
      <rect x="7" y="2" width="16" height="1" fill="#ff6666"/>
      <rect x="5" y="3" width="20" height="1" fill="#ff6666"/>
      <rect x="4" y="4" width="22" height="1" fill="#ff6666"/>
      <rect x="3" y="5" width="24" height="2" fill="#ff6666"/>
      <rect x="2" y="7" width="26" height="3" fill="#ff6666"/>
      <rect x="11" y="1" width="2" height="1" fill="#fff7e8"/>
      <rect x="17" y="1" width="2" height="1" fill="#fff7e8"/>
      <rect x="9" y="2" width="3" height="1" fill="#fff7e8"/>
      <rect x="18" y="2" width="3" height="1" fill="#fff7e8"/>
      <rect x="8" y="3" width="4" height="2" fill="#fff7e8"/>
      <rect x="18" y="3" width="4" height="2" fill="#fff7e8"/>
      <rect x="7" y="5" width="5" height="5" fill="#fff7e8"/>
      <rect x="18" y="5" width="5" height="5" fill="#fff7e8"/>
      <rect x="13" y="1" width="4" height="1" fill="#ff9e9e"/>
      <rect x="9" y="2" width="2" height="1" fill="#ffffff"/>
      <rect x="14" y="2" width="2" height="1" fill="#ff9e9e"/>
      <rect x="2" y="9" width="5" height="1" fill="#e04848"/>
      <rect x="7" y="9" width="5" height="1" fill="#e6dac3"/>
      <rect x="12" y="9" width="6" height="1" fill="#e04848"/>
      <rect x="18" y="9" width="5" height="1" fill="#e6dac3"/>
      <rect x="23" y="9" width="5" height="1" fill="#e04848"/>
      <rect x="2" y="10" width="26" height="1" fill="#121218"/>
      <rect x="6" y="11" width="1" height="1" fill="#121218"/>
      <rect x="11" y="11" width="1" height="1" fill="#121218"/>
      <rect x="18" y="11" width="1" height="1" fill="#121218"/>
      <rect x="23" y="11" width="1" height="1" fill="#121218"/>
      <rect x="4" y="11" width="1" height="1" fill="#3a3d4f"/>
      <rect x="5" y="12" width="1" height="1" fill="#3a3d4f"/>
      <rect x="6" y="13" width="1" height="1" fill="#3a3d4f"/>
      <rect x="7" y="14" width="1" height="1" fill="#3a3d4f"/>
      <rect x="8" y="15" width="1" height="1" fill="#3a3d4f"/>
      <rect x="9" y="16" width="1" height="1" fill="#3a3d4f"/>
      <rect x="10" y="17" width="1" height="1" fill="#3a3d4f"/>
      <rect x="11" y="18" width="1" height="1" fill="#3a3d4f"/>
      <rect x="12" y="19" width="1" height="1" fill="#3a3d4f"/>
      <rect x="13" y="20" width="1" height="1" fill="#3a3d4f"/>
      <rect x="11" y="12" width="1" height="2" fill="#52566e"/>
      <rect x="12" y="14" width="1" height="2" fill="#52566e"/>
      <rect x="13" y="16" width="1" height="2" fill="#52566e"/>
      <rect x="14" y="18" width="1" height="2" fill="#52566e"/>
      <rect x="18" y="12" width="1" height="2" fill="#52566e"/>
      <rect x="17" y="14" width="1" height="2" fill="#52566e"/>
      <rect x="16" y="16" width="1" height="2" fill="#52566e"/>
      <rect x="15" y="18" width="1" height="2" fill="#52566e"/>
      <rect x="25" y="11" width="1" height="1" fill="#3a3d4f"/>
      <rect x="24" y="12" width="1" height="1" fill="#3a3d4f"/>
      <rect x="23" y="13" width="1" height="1" fill="#3a3d4f"/>
      <rect x="22" y="14" width="1" height="1" fill="#3a3d4f"/>
      <rect x="21" y="15" width="1" height="1" fill="#3a3d4f"/>
      <rect x="20" y="16" width="1" height="1" fill="#3a3d4f"/>
      <rect x="19" y="17" width="1" height="1" fill="#3a3d4f"/>
      <rect x="18" y="18" width="1" height="1" fill="#3a3d4f"/>
      <rect x="17" y="19" width="1" height="1" fill="#3a3d4f"/>
      <rect x="16" y="20" width="1" height="1" fill="#3a3d4f"/>
      <rect x="14" y="20" width="2" height="2" fill="#121218"/>
    </svg>`;

  const PIXEL_HEART_SVG = `
    <svg width="14" height="12" viewBox="0 0 7 6" shape-rendering="crispEdges">
      <rect x="1" y="0" width="2" height="1" fill="#ff5e95"/>
      <rect x="4" y="0" width="2" height="1" fill="#ff5e95"/>
      <rect x="0" y="1" width="7" height="2" fill="#ff5e95"/>
      <rect x="1" y="1" width="1" height="1" fill="#ffb8d0"/>
      <rect x="1" y="3" width="5" height="1" fill="#ff5e95"/>
      <rect x="2" y="4" width="3" height="1" fill="#ff5e95"/>
      <rect x="3" y="5" width="1" height="1" fill="#ff5e95"/>
    </svg>`;

  const PIXEL_STAR_SVG = `
    <svg width="12" height="12" viewBox="0 0 6 6" shape-rendering="crispEdges">
      <rect x="2" y="0" width="2" height="6" fill="#ffd426"/>
      <rect x="0" y="2" width="6" height="2" fill="#ffd426"/>
      <rect x="2" y="2" width="2" height="2" fill="#fff7c2"/>
    </svg>`;

  const PIXEL_SWEAT_SVG = `
    <svg width="10" height="14" viewBox="0 0 5 7" shape-rendering="crispEdges">
      <rect x="2" y="0" width="1" height="1" fill="#1a1a24"/>
      <rect x="1" y="1" width="1" height="2" fill="#1a1a24"/>
      <rect x="3" y="1" width="1" height="2" fill="#1a1a24"/>
      <rect x="2" y="1" width="1" height="2" fill="#5ce1ff"/>
      <rect x="0" y="3" width="1" height="3" fill="#1a1a24"/>
      <rect x="4" y="3" width="1" height="3" fill="#1a1a24"/>
      <rect x="1" y="3" width="3" height="3" fill="#38bdf8"/>
      <rect x="1" y="3" width="1" height="1" fill="#e0f7ff"/>
      <rect x="1" y="6" width="3" height="1" fill="#1a1a24"/>
    </svg>`;

  function formatTokens(n) {
    if (!Number.isFinite(n) || n <= 0) return "0";
    if (n >= 1000000) return (n / 1000000).toFixed(2).replace(/\.?0+$/, "") + "M";
    if (n >= 1000) return (n / 1000).toFixed(1).replace(/\.0$/, "") + "k";
    return String(Math.round(n));
  }

  function resolveMaxTokens(modelName, explicitMax) {
    if (explicitMax && explicitMax > 0) return explicitMax;
    if (!modelName) return 1000000;
    const norm = String(modelName).toLowerCase().replace(/[\s_]+/g, "-");
    for (const [prefix, limit] of Object.entries(MODEL_WINDOWS)) {
      if (norm.startsWith(prefix)) return limit;
    }
    return null;
  }

  class AntigravityNekoPet {
    constructor(options = {}) {
      this.skinsUrl = options.skinsUrl || "./assets/skins.json";
      this.skinsData = options.skinsData || null;
      this.anchorSelector = options.anchorSelector || null;
      this.desktopMode = Boolean(options.desktopMode);
      this.onChange = options.onChange || (() => {});

      this.skins = [];
      this.prefs = this._loadPrefs();
      this.lang = options.lang || this.prefs.lang || detectDefaultLang();

      this.state = "idle";
      this.toolName = "";
      this.isDialogOpen = false;
      this.isHovering = false;
      this.isDragging = false;
      this.isParachuting = false;
      this.facing = "left";
      this.desktopOpenBelow = false;
      this.isBlinking = false;
      this.workAltFrame = false;
      this.dragAltFrame = false;
      this.happyOverrideUntil = 0;

      this._floorY = null;
      this._parachuteRafId = null;
      this._parachuteFrameTimer = null;

      this._swingAngle = 0;
      this._swingVel = 0;
      this._dragVx = 0;
      this._dragStartTime = 0;
      this._dragRafId = null;
      this._dragFrameTimer = null;

      this.conversations = new Map();
      this.activeConversationId = "conv-default";
      this._ensureConversation(this.activeConversationId, {
        title: "Session",
        model: "Gemini 4",
        inputTokens: 0,
        cacheReadTokens: 0,
        outputTokens: 0,
        maxTokens: 1000000,
      });

      this._clickTimestamps = [];
      this._singleClickTimer = null;
      this._hoverTimer = null;
      this._speechTimer = null;
      this._doneTimer = null;
      this._blinkTimer = null;
      this._workAnimTimer = null;
      this._idleSleepTimer = null;
      this._speechActive = false;

      this._buildDOM();
      this._bindEvents();
    }

    _t() {
      return I18N[this.lang === "zh" ? "zh" : "en"];
    }

    _skinName(skin) {
      if (!skin) return "";
      return this.lang === "zh" ? (skin.name_zh || skin.name) : (skin.name || skin.name_zh);
    }

    _skinTag(skin) {
      if (!skin) return "";
      return this.lang === "zh" ? (skin.tag_zh || skin.tag || this._skinName(skin)) : (skin.tag || skin.tag_zh || this._skinName(skin));
    }

    _skinLines(skin) {
      if (!skin) return ["Meow~ ♡"];
      const list = this.lang === "zh" ? (skin.lines_zh || skin.lines) : (skin.lines || skin.lines_zh);
      return Array.isArray(list) && list.length ? list : ["Meow~ ♡"];
    }

    _localizedToolName(raw) {
      const t = this._t();
      const key = normalizeToolKey(raw);
      return t.tools[key] || raw || t.badgeWorking;
    }

    setLanguage(lang, notifyNative = true) {
      const next = String(lang || "").toLowerCase().startsWith("zh") ? "zh" : "en";
      this.lang = next;
      this.prefs.lang = next;
      this._savePrefs();
      this._applyStaticLocale();
      this._renderSkinGrid();
      this._syncUI();
      if (this.isHovering && !this.isDialogOpen && !this._speechActive) {
        this._showBriefBubble();
      }
      if (notifyNative && this.desktopMode) {
        this._postNative({ type: "langChange", lang: next });
      }
      this.onChange(this.getSnapshot());
    }

    toggleLanguage() {
      this.setLanguage(this.lang === "zh" ? "en" : "zh", true);
    }

    async init() {
      try {
        const data = this.skinsData || (await (await fetch(this.skinsUrl)).json());
        this.skins = data.skins || [];
        if (!this.prefs.skin || !this.skins.some((s) => s.id === this.prefs.skin)) {
          this.prefs.skin = data.defaultSkin || (this.skins[0] && this.skins[0].id) || "white";
        }
      } catch (err) {
        console.error("[AntigravityNeko] Failed to load skins.json:", err);
        this.skins = [
          { id: "white", name: "Snow", name_zh: "小白", basePath: "./assets/cats/white", lines: ["Meow~"] },
        ];
        this.prefs.skin = "white";
      }

      this._preloadSprites();
      this._applyStaticLocale();
      this._renderSkinGrid();
      this._applySize(this.prefs.size || 76, false);
      this._applyInitialPosition();
      this._syncUI();
      this._startAnimLoops();
      return this;
    }

    _loadPrefs() {
      try {
        const raw = localStorage.getItem(STORAGE_KEY);
        if (raw) return JSON.parse(raw);
      } catch (_) {}
      return { skin: "white", size: 76, pos: null, lang: null };
    }

    _savePrefs() {
      try {
        localStorage.setItem(STORAGE_KEY, JSON.stringify(this.prefs));
      } catch (_) {}
    }

    _currentSkin() {
      return this.skins.find((s) => s.id === this.prefs.skin) || this.skins[0];
    }

    _spriteUrl(skinId, frameName) {
      const skin = this.skins.find((s) => s.id === skinId) || this._currentSkin();
      return `${skin.basePath}/${frameName}.png`;
    }

    _preloadSprites() {
      const frames = ["idle", "blink", "work", "work_alt", "work_blink", "drag_1", "drag_2", "happy", "sleep", "error"];
      const orderedSkins = [
        ...this.skins.filter((s) => s.id === this.prefs.skin),
        ...this.skins.filter((s) => s.id !== this.prefs.skin),
      ];
      const urls = [];
      for (const skin of orderedSkins) {
        for (const f of frames) {
          urls.push(`${skin.basePath}/${f}.png`);
        }
      }
      let idx = 0;
      const loadNext = () => {
        if (idx >= urls.length) return;
        const img = new Image();
        img.onload = loadNext;
        img.onerror = loadNext;
        img.src = urls[idx++];
      };
      loadNext();
      loadNext();
    }

    _buildDOM() {
      const t = this._t();
      this.root = document.createElement("div");
      this.root.className = this.desktopMode ? "agy-pet-root is-desktop-mode" : "agy-pet-root";
      this.root.setAttribute("role", "region");
      this.root.setAttribute("aria-label", t.ariaRegion);

      this.root.innerHTML = `
        <div class="agy-pet-stage" data-state="idle" data-facing="left">
          <div class="agy-pet-bubble" aria-live="polite"></div>

          <div class="agy-pet-dialog" role="dialog" aria-label="${t.ariaDialog}">
            <div class="agy-dlg-head">
              <div class="agy-dlg-title">
                <img class="agy-dlg-avatar" alt="" />
                <span class="agy-dlg-name"></span>
                <span class="agy-dlg-status-pill"></span>
              </div>
              <div class="agy-dlg-head-actions">
                <button type="button" class="agy-px-icon-btn" data-action="lang-toggle"></button>
                <button type="button" class="agy-px-icon-btn" data-action="pet-head"></button>
                <button type="button" class="agy-px-icon-btn" data-action="close">×</button>
              </div>
            </div>

            <div class="agy-dlg-body">
              <div class="agy-dlg-section">
                <div class="agy-dlg-label-row">
                  <span data-i18n="ctxLabel"></span>
                  <span class="agy-ctx-model-tag">Gemini 4</span>
                </div>
                <div class="agy-ctx-card">
                  <div class="agy-ctx-nums">
                    <span class="agy-ctx-main">0 / 1M</span>
                    <span class="agy-ctx-pct is-ok">0%</span>
                  </div>
                  <div class="agy-ctx-bar" aria-hidden="true">
                    ${Array.from({ length: 10 }, () => `<span class="agy-ctx-seg"></span>`).join("")}
                  </div>
                  <div class="agy-ctx-meta">
                    <span class="agy-ctx-breakdown"></span>
                    <span class="agy-ctx-out"></span>
                  </div>
                  <div class="agy-ctx-alert"></div>
                </div>
              </div>

              <div class="agy-dlg-section">
                <div class="agy-dlg-label-row">
                  <span data-i18n="skinLabel"></span>
                  <span class="agy-skin-tag"></span>
                </div>
                <div class="agy-skin-grid"></div>
              </div>

              <div class="agy-dlg-section">
                <div class="agy-dlg-label-row">
                  <span data-i18n="sizeLabel"></span>
                  <span class="agy-size-val">76px</span>
                </div>
                <div class="agy-size-row">
                  ${SIZE_OPTIONS.map(
                    (s) => `<button type="button" class="agy-size-btn" data-size="${s.px}"></button>`
                  ).join("")}
                </div>
              </div>

              <div class="agy-dlg-hint"></div>
            </div>
          </div>

          <div class="agy-pet-sprite-wrap">
            <div class="agy-pet-ground-shadow"></div>
            <div class="agy-pet-swing">
              <div class="agy-pet-parachute">${PIXEL_PARACHUTE_SVG}</div>
              <div class="agy-pet-flip">
                <img class="agy-pet-sprite" alt="${t.ariaSprite}" draggable="false" />
              </div>
            </div>
            <div class="agy-pet-fx-layer">
              <div class="agy-pet-state-badge">...</div>
              <div class="agy-pet-sweat">${PIXEL_SWEAT_SVG}</div>
            </div>
          </div>
        </div>
      `;

      document.body.appendChild(this.root);

      this.stageEl = this.root.querySelector(".agy-pet-stage");
      this.spriteWrapEl = this.root.querySelector(".agy-pet-sprite-wrap");
      this.swingEl = this.root.querySelector(".agy-pet-swing");
      this.spriteEl = this.root.querySelector(".agy-pet-sprite");
      this.fxLayerEl = this.root.querySelector(".agy-pet-fx-layer");
      this.stateBadgeEl = this.root.querySelector(".agy-pet-state-badge");
      this.bubbleEl = this.root.querySelector(".agy-pet-bubble");
      this.dialogEl = this.root.querySelector(".agy-pet-dialog");
      this.avatarEl = this.root.querySelector(".agy-dlg-avatar");
      this.nameEl = this.root.querySelector(".agy-dlg-name");
      this.statusPillEl = this.root.querySelector(".agy-dlg-status-pill");
      this.langBtnEl = this.root.querySelector('[data-action="lang-toggle"]');
      this.petBtnEl = this.root.querySelector('[data-action="pet-head"]');
      this.closeBtnEl = this.root.querySelector('[data-action="close"]');
      this.modelTagEl = this.root.querySelector(".agy-ctx-model-tag");
      this.ctxMainEl = this.root.querySelector(".agy-ctx-main");
      this.ctxPctEl = this.root.querySelector(".agy-ctx-pct");
      this.ctxSegs = Array.from(this.root.querySelectorAll(".agy-ctx-seg"));
      this.ctxBreakdownEl = this.root.querySelector(".agy-ctx-breakdown");
      this.ctxOutEl = this.root.querySelector(".agy-ctx-out");
      this.ctxAlertEl = this.root.querySelector(".agy-ctx-alert");
      this.skinGridEl = this.root.querySelector(".agy-skin-grid");
      this.skinTagEl = this.root.querySelector(".agy-skin-tag");
      this.sizeValEl = this.root.querySelector(".agy-size-val");
      this.sizeBtns = Array.from(this.root.querySelectorAll(".agy-size-btn"));
      this.hintEl = this.root.querySelector(".agy-dlg-hint");
    }

    _applyStaticLocale() {
      const t = this._t();
      this.root.setAttribute("aria-label", t.ariaRegion);
      this.dialogEl.setAttribute("aria-label", t.ariaDialog);
      this.spriteEl.setAttribute("alt", t.ariaSprite);
      this.langBtnEl.textContent = t.langBtn;
      this.langBtnEl.title = t.langTitle;
      this.petBtnEl.textContent = t.petBtn;
      this.petBtnEl.title = t.petTitle;
      this.closeBtnEl.title = t.closeTitle;
      this.dialogEl.querySelector('[data-i18n="ctxLabel"]').textContent = t.ctxLabel;
      this.dialogEl.querySelector('[data-i18n="skinLabel"]').textContent = t.skinLabel;
      this.dialogEl.querySelector('[data-i18n="sizeLabel"]').textContent = t.sizeLabel;
      this.ctxAlertEl.textContent = t.ctxAlert;
      this.hintEl.textContent = t.hint;
      this.sizeBtns.forEach((btn) => {
        const px = Number(btn.dataset.size);
        btn.textContent = t.sizes[px] || `${px}px`;
      });
      if (this.state === "thinking") {
        this.stateBadgeEl.textContent = t.badgeThinking;
      } else if (this.state === "tool_use") {
        this.stateBadgeEl.textContent = this._localizedToolName(this.toolName);
      }
    }

    _renderSkinGrid() {
      this.skinGridEl.innerHTML = this.skins
        .map((s) => {
          const name = this._skinName(s);
          const tag = this._skinTag(s);
          return `
          <button type="button" class="agy-skin-btn" data-skin="${s.id}" title="${name} (${tag})">
            <img class="agy-skin-thumb" src="${s.basePath}/idle.png" alt="${name}" />
            <span>${name}</span>
          </button>`;
        })
        .join("");

      this.skinGridEl.querySelectorAll(".agy-skin-btn").forEach((btn) => {
        btn.addEventListener("click", (e) => {
          e.stopPropagation();
          this.setSkin(btn.dataset.skin);
        });
      });
    }

    _postNative(msg) {
      try {
        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.petBridge) {
          window.webkit.messageHandlers.petBridge.postMessage(msg);
        }
      } catch (_) {}
    }

    _notifyHitRects() {
      if (!this.desktopMode) return;
      const rects = [];
      const pad = 6;
      const sr = this.spriteWrapEl.getBoundingClientRect();
      if (sr.width > 0 && sr.height > 0) {
        rects.push({
          x: Math.floor(sr.left - pad),
          y: Math.floor(sr.top - pad),
          w: Math.ceil(sr.width + pad * 2),
          h: Math.ceil(sr.height + pad * 2),
        });
      }
      if (this.isDialogOpen) {
        const dr = this.dialogEl.getBoundingClientRect();
        if (dr.width > 0 && dr.height > 0) {
          rects.push({
            x: Math.floor(dr.left - 4),
            y: Math.floor(dr.top - 4),
            w: Math.ceil(dr.width + 8),
            h: Math.ceil(dr.height + 8),
          });
        }
      }
      this._postNative({
        type: "hitRects",
        rects,
        isDialogOpen: this.isDialogOpen,
        isDragging: this.isDragging,
        size: this.prefs.size || 76,
      });
    }

    _applyInitialPosition() {
      if (this.desktopMode) {
        this._layoutDesktopAnchor();
        return;
      }
      if (this.prefs.pos && typeof this.prefs.pos.x === "number" && typeof this.prefs.pos.y === "number") {
        this._setPosition(this.prefs.pos.x, this.prefs.pos.y, false);
        this._floorY = this._pos.y;
        return;
      }
      this.snapToAnchor(false);
    }

    _layoutDesktopAnchor() {
      const w = this.prefs.size || 76;
      const h = Math.round((w * 38) / 36);
      const cx = Math.round((window.innerWidth - w) / 2);
      const cy = this.desktopOpenBelow ? 18 : Math.max(18, window.innerHeight - h - 18);
      this.root.style.left = `${cx}px`;
      this.root.style.top = `${cy}px`;
      this._pos = { x: cx, y: cy };
      this.dialogEl.classList.toggle("pos-below", this.desktopOpenBelow);
      this.dialogEl.classList.remove("pos-left");
      this.bubbleEl.classList.toggle("is-below", this.desktopOpenBelow);
      this.bubbleEl.classList.remove("align-left", "align-right");
      requestAnimationFrame(() => this._notifyHitRects());
    }

    setDesktopMetrics(opts = {}) {
      if (!this.desktopMode) return;
      if (opts.facing && opts.facing !== this.facing) {
        this.facing = opts.facing;
        this.stageEl.setAttribute("data-facing", opts.facing);
      }
      if (typeof opts.openBelow === "boolean" && opts.openBelow !== this.desktopOpenBelow) {
        this.desktopOpenBelow = opts.openBelow;
        this._layoutDesktopAnchor();
      }
    }

    updateDesktopDrag(vx, facing) {
      if (!this.isDragging) return;
      this._dragVx = this._dragVx * 0.45 + vx * 0.55;
      if (facing && facing !== this.facing) {
        this.facing = facing;
        this.stageEl.setAttribute("data-facing", facing);
      }
    }

    endDesktopDrag() {
      if (!this.isDragging) return;
      this._endScruffDrag(true);
    }

    startDesktopParachute() {
      this.isDragging = false;
      clearInterval(this._dragFrameTimer);
      cancelAnimationFrame(this._dragRafId);
      this.stageEl.classList.remove("is-dragging", "is-landing", "is-bouncing");

      this.isParachuting = true;
      this.dragAltFrame = false;
      this.stageEl.classList.add("is-parachuting");
      this._renderSprite();
      this._startParachuteKickLoop();
      this._notifyHitRects();
    }

    updateDesktopParachute(tiltDeg, progress, facing) {
      if (!this.isParachuting) return;
      this.swingEl.style.setProperty("--pet-swing-deg", `${tiltDeg.toFixed(2)}deg`);
      this._applyParachuteShadow(progress);
      if (facing && facing !== this.facing) {
        this.facing = facing;
        this.stageEl.setAttribute("data-facing", facing);
      }
    }

    endDesktopParachute() {
      if (!this.isParachuting) return;
      this._finishParachuteLanding();
      this._notifyHitRects();
    }

    snapToAnchor(save = false) {
      this._cancelParachute();
      const w = this.prefs.size || 76;
      const h = Math.round((w * 38) / 36);
      if (this.anchorSelector) {
        const anchor = document.querySelector(this.anchorSelector);
        if (anchor) {
          const rect = anchor.getBoundingClientRect();
          const x = Math.round(rect.right - w - 12);
          const y = Math.round(rect.top - h + Math.round(h * 0.08));
          this._setPosition(x, y, save);
          this._floorY = this._pos.y;
          return;
        }
      }
      this._setPosition(window.innerWidth - w - 48, window.innerHeight - h - 140, save);
      this._floorY = this._pos.y;
    }

    _setPosition(x, y, save = true) {
      const w = this.prefs.size || 76;
      const h = Math.round((w * 38) / 36);
      const pad = 8;
      const cx = Math.max(pad, Math.min(window.innerWidth - w - pad, x));
      const cy = Math.max(pad, Math.min(window.innerHeight - h - pad, y));
      this.root.style.left = `${cx}px`;
      this.root.style.top = `${cy}px`;
      this._pos = { x: cx, y: cy };

      const nextFacing = cx + w / 2 >= window.innerWidth / 2 ? "left" : "right";
      if (nextFacing !== this.facing) {
        this.facing = nextFacing;
        this.stageEl.setAttribute("data-facing", nextFacing);
      }

      if (save) {
        this.prefs.pos = { x: cx, y: cy };
        this._savePrefs();
      }
      this._updatePopoverPlacement();
    }

    _updatePopoverPlacement() {
      if (this.desktopMode) {
        // Keep bubbles strictly centered inside the compact NSPanel so they never clip!
        this.bubbleEl.classList.toggle("is-below", this.desktopOpenBelow);
        this.bubbleEl.classList.remove("align-left", "align-right");
        return;
      }
      if (!this._pos) return;
      const dialogW = 266;
      const dialogH = 340;
      const openBelow = this._pos.y < dialogH + 20;
      const alignLeft = this._pos.x < dialogW - 40;

      this.dialogEl.classList.toggle("pos-below", openBelow);
      this.dialogEl.classList.toggle("pos-left", alignLeft);

      this.bubbleEl.classList.toggle("is-below", this._pos.y < 52);
      this.bubbleEl.classList.remove("align-left", "align-right");
      if (this._pos.x < 90) {
        this.bubbleEl.classList.add("align-left");
      } else if (window.innerWidth - this._pos.x < 160) {
        this.bubbleEl.classList.add("align-right");
      }
    }

    _bindEvents() {
      this.dialogEl.addEventListener("pointerdown", (e) => e.stopPropagation());
      this.dialogEl.addEventListener("click", (e) => e.stopPropagation());

      this.closeBtnEl.addEventListener("click", () => this.closeDialog());
      this.petBtnEl.addEventListener("click", () => this.triggerEasterEgg(true));
      this.langBtnEl.addEventListener("click", () => this.toggleLanguage());
      this.sizeBtns.forEach((btn) => {
        btn.addEventListener("click", () => this.setSize(Number(btn.dataset.size)));
      });

      document.addEventListener("pointerdown", (e) => {
        if (this.isDialogOpen && !this.root.contains(e.target)) {
          this.closeDialog();
        }
      });
      document.addEventListener("keydown", (e) => {
        if (e.key === "Escape" && this.isDialogOpen) {
          this.closeDialog();
        }
      });

      window.addEventListener("resize", () => {
        if (this.desktopMode) {
          this._layoutDesktopAnchor();
        } else if (this._pos) {
          this._setPosition(this._pos.x, this._pos.y, false);
        }
      });

      this.spriteWrapEl.addEventListener("pointerenter", () => {
        this.isHovering = true;
        clearTimeout(this._hoverTimer);
        this._hoverTimer = setTimeout(() => {
          if (this.isHovering && !this.isDragging && !this.isParachuting && !this.isDialogOpen && !this._speechActive) {
            this._showBriefBubble();
          }
        }, 120);
      });

      this.spriteWrapEl.addEventListener("pointerleave", () => {
        this.isHovering = false;
        clearTimeout(this._hoverTimer);
        if (!this._speechActive) {
          this._hideBubble();
        }
      });

      let startX = 0;
      let startY = 0;
      let prevClientX = 0;
      let originX = 0;
      let originY = 0;
      let moved = false;
      let pointerActive = false;

      this.spriteWrapEl.addEventListener("pointerdown", (e) => {
        if (e.button !== 0) return;
        e.preventDefault();
        pointerActive = true;
        moved = false;
        startX = e.clientX;
        startY = e.clientY;
        prevClientX = e.clientX;
        originX = this._pos ? this._pos.x : 0;
        originY = this._pos ? this._pos.y : 0;
        try { this.spriteWrapEl.setPointerCapture(e.pointerId); } catch (_) {}
      });

      this.spriteWrapEl.addEventListener("pointermove", (e) => {
        if (!pointerActive) return;
        const dx = e.clientX - startX;
        const dy = e.clientY - startY;
        const stepDx = e.clientX - prevClientX;
        prevClientX = e.clientX;

        if (!moved && Math.hypot(dx, dy) >= 4) {
          moved = true;
          this._beginScruffDrag();
          if (this.desktopMode) {
            this._postNative({ type: "dragStart" });
          }
        }
        if (moved && !this.desktopMode) {
          this._dragVx = this._dragVx * 0.45 + stepDx * 0.55;
          this._setPosition(originX + dx, originY + dy, false);
        }
      });

      const endPointer = (e) => {
        if (!pointerActive) return;
        pointerActive = false;
        try {
          if (this.spriteWrapEl.hasPointerCapture(e.pointerId)) {
            this.spriteWrapEl.releasePointerCapture(e.pointerId);
          }
        } catch (_) {}
        if (moved) {
          if (this.desktopMode) {
            this._postNative({ type: "dragEnd" });
          } else {
            const floorY = this._getBrowserFloorY();
            if (this._pos && floorY - this._pos.y >= 55) {
              this._startBrowserParachute(floorY);
            } else {
              if (this._pos) this._floorY = this._pos.y;
              this._endScruffDrag(true);
              this._setPosition(this._pos.x, this._pos.y, true);
            }
          }
          return;
        }
        this._handleCatClick();
      };

      this.spriteWrapEl.addEventListener("pointerup", endPointer);
      this.spriteWrapEl.addEventListener("pointercancel", endPointer);

      this.spriteWrapEl.addEventListener("contextmenu", (e) => {
        if (!this.desktopMode) return;
        e.preventDefault();
        e.stopPropagation();
        this.closeDialog();
        this._hideBubble();
        this._postNative({
          type: "contextMenu",
          x: Math.round(e.clientX),
          y: Math.round(e.clientY),
        });
      });
    }

    _beginScruffDrag() {
      this._cancelParachute();
      this.isDragging = true;
      this.dragAltFrame = false;
      this._dragStartTime = Date.now();
      this._swingAngle = 0;
      this._swingVel = 0;
      this._dragVx = 0;

      if (this.state === "sleep") {
        this.setState("idle");
      }
      this.stageEl.classList.remove("is-landing", "is-bouncing", "is-parachuting");
      this.stageEl.classList.add("is-dragging");
      this._hideBubble();
      this._renderSprite();

      clearInterval(this._dragFrameTimer);
      this._dragFrameTimer = setInterval(() => {
        if (!this.isDragging) return;
        this.dragAltFrame = !this.dragAltFrame;
        this._renderSprite();
      }, 270);

      cancelAnimationFrame(this._dragRafId);
      const tick = () => {
        if (!this.isDragging) return;
        const targetTorque = Math.max(-24, Math.min(24, this._dragVx * 1.45));
        this._dragVx *= 0.78;
        const acc = (targetTorque - this._swingAngle) * 0.16;
        this._swingVel = (this._swingVel + acc) * 0.82;
        this._swingAngle = Math.max(-28, Math.min(28, this._swingAngle + this._swingVel));
        this.swingEl.style.setProperty("--pet-swing-deg", `${this._swingAngle.toFixed(2)}deg`);
        this._dragRafId = requestAnimationFrame(tick);
      };
      this._dragRafId = requestAnimationFrame(tick);
    }

    _endScruffDrag(showBubble = true) {
      const heldMs = Date.now() - this._dragStartTime;
      this.isDragging = false;
      clearInterval(this._dragFrameTimer);
      cancelAnimationFrame(this._dragRafId);
      this._swingAngle = 0;
      this._swingVel = 0;
      this._dragVx = 0;
      this.swingEl.style.setProperty("--pet-swing-deg", "0deg");
      this.stageEl.classList.remove("is-dragging");

      this._renderSprite();
      this._land();
      this._resetIdleSleepTimer();

      if (showBubble && !this.isDialogOpen && (heldMs >= 520 || Math.random() < 0.45)) {
        const lines = this._t().dragLandLines;
        this._showSpeechBubble(lines[Math.floor(Math.random() * lines.length)], 1650);
      }
    }

    _getBrowserFloorY() {
      if (typeof this._floorY === "number") return this._floorY;
      const w = this.prefs.size || 76;
      const h = Math.round((w * 38) / 36);
      if (this.anchorSelector) {
        const anchor = document.querySelector(this.anchorSelector);
        if (anchor) {
          return Math.round(anchor.getBoundingClientRect().top - h + Math.round(h * 0.08));
        }
      }
      return window.innerHeight - h - 140;
    }

    _startParachuteKickLoop() {
      clearInterval(this._parachuteFrameTimer);
      this._parachuteFrameTimer = setInterval(() => {
        if (!this.isParachuting) return;
        this.dragAltFrame = !this.dragAltFrame;
        this._renderSprite();
      }, 420);
    }

    _applyParachuteShadow(progress) {
      const p = Math.max(0, Math.min(1, progress));
      const scale = 0.52 + 0.48 * p;
      const opacity = 0.24 + 0.72 * p;
      const offsetY = Math.round(14 * (1 - p));
      this.stageEl.style.setProperty("--pet-chute-shadow-scale", scale.toFixed(2));
      this.stageEl.style.setProperty("--pet-chute-shadow-opacity", opacity.toFixed(2));
      this.stageEl.style.setProperty("--pet-chute-shadow-y", `${offsetY}px`);
    }

    _startBrowserParachute(targetY) {
      this.isDragging = false;
      clearInterval(this._dragFrameTimer);
      cancelAnimationFrame(this._dragRafId);
      this.stageEl.classList.remove("is-dragging", "is-landing", "is-bouncing");

      this.isParachuting = true;
      this.dragAltFrame = false;
      this.stageEl.classList.add("is-parachuting");
      this._renderSprite();
      this._startParachuteKickLoop();

      const startX = this._pos.x;
      const startY = this._pos.y;
      const totalDist = Math.max(1, targetY - startY);
      const speedPxPerSec = 76;
      let curY = startY;
      let lastTs = performance.now();
      let elapsed = 0;

      const step = (ts) => {
        if (!this.isParachuting) return;
        const dt = Math.min(0.05, (ts - lastTs) / 1000);
        lastTs = ts;
        elapsed += dt;

        const remaining = targetY - curY;
        const easeFactor = remaining < 36 ? 0.55 + 0.45 * (remaining / 36) : 1;
        curY += speedPxPerSec * easeFactor * dt;

        const progress = Math.min(1, (curY - startY) / totalDist);
        const taper = remaining < 48 ? Math.max(0, remaining / 48) : 1;
        const swayX = Math.sin(elapsed * 2.5) * 20 * taper;
        const tiltDeg = Math.cos(elapsed * 2.5) * 9.5 * taper;

        this.swingEl.style.setProperty("--pet-swing-deg", `${tiltDeg.toFixed(2)}deg`);
        this._applyParachuteShadow(progress);

        if (curY >= targetY) {
          this._setPosition(startX, targetY, true);
          this._finishParachuteLanding();
          return;
        }

        this._setPosition(startX + swayX, curY, false);
        this._parachuteRafId = requestAnimationFrame(step);
      };

      this._parachuteRafId = requestAnimationFrame(step);
    }

    _finishParachuteLanding() {
      this.isParachuting = false;
      clearInterval(this._parachuteFrameTimer);
      cancelAnimationFrame(this._parachuteRafId);
      this.stageEl.classList.remove("is-parachuting");
      this.swingEl.style.setProperty("--pet-swing-deg", "0deg");
      this._renderSprite();
      this._land();
      this._spawnParticle("star");
      this._resetIdleSleepTimer();

      if (!this.isDialogOpen) {
        const lines = this._t().parachuteLandLines;
        this._showSpeechBubble(lines[Math.floor(Math.random() * lines.length)], 1850);
      }
    }

    _cancelParachute() {
      if (!this.isParachuting) return;
      this.isParachuting = false;
      clearInterval(this._parachuteFrameTimer);
      cancelAnimationFrame(this._parachuteRafId);
      this.stageEl.classList.remove("is-parachuting");
      this.swingEl.style.setProperty("--pet-swing-deg", "0deg");
    }

    _land() {
      this.stageEl.classList.remove("is-landing");
      void this.stageEl.offsetWidth;
      this.stageEl.classList.add("is-landing");
      setTimeout(() => this.stageEl.classList.remove("is-landing"), 340);
    }

    _handleCatClick() {
      const now = Date.now();
      this._clickTimestamps = this._clickTimestamps.filter((t) => now - t < 650);
      this._clickTimestamps.push(now);

      if (this.state === "sleep") {
        this.setState("idle");
      }
      this._resetIdleSleepTimer();

      if (this._clickTimestamps.length >= 3) {
        clearTimeout(this._singleClickTimer);
        this.closeDialog();
        this.triggerEasterEgg(false);
        return;
      }

      clearTimeout(this._singleClickTimer);
      this._singleClickTimer = setTimeout(() => {
        if (this._clickTimestamps.length < 3) {
          this._bounce();
          this.toggleDialog();
        }
      }, 190);
    }

    triggerEasterEgg(keepDialog = false) {
      this.happyOverrideUntil = Date.now() + 1800;
      this._bounce();
      this._renderSprite();
      const count = Math.min(6, Math.max(3, this._clickTimestamps.length));
      for (let i = 0; i < count; i++) {
        setTimeout(() => this._spawnParticle("heart"), i * 75);
      }

      const lines = this._skinLines(this._currentSkin());
      const line = lines[Math.floor(Math.random() * lines.length)];
      if (!keepDialog) {
        this._showSpeechBubble(line, 2100);
      }
      setTimeout(() => this._renderSprite(), 1850);
    }

    _bounce() {
      this.stageEl.classList.remove("is-bouncing");
      void this.stageEl.offsetWidth;
      this.stageEl.classList.add("is-bouncing");
      setTimeout(() => this.stageEl.classList.remove("is-bouncing"), 460);
    }

    _spawnParticle(kind) {
      const el = document.createElement("div");
      el.className = "agy-pet-particle";
      el.innerHTML = kind === "star" ? PIXEL_STAR_SVG : PIXEL_HEART_SVG;
      const x = 18 + Math.random() * (this.prefs.size - 14);
      const y = 14 + Math.random() * 14;
      const dx = Math.round((Math.random() - 0.5) * 34);
      el.style.left = `${x}px`;
      el.style.top = `${y}px`;
      el.style.setProperty("--dx", `${dx}px`);
      this.fxLayerEl.appendChild(el);
      setTimeout(() => el.remove(), 900);
    }

    _showBriefBubble() {
      const t = this._t();
      const ctx = this.getActiveContext();
      const total = ctx.inputTokens + ctx.cacheReadTokens;
      const pct = ctx.maxTokens ? Math.min(100, Math.round((total / ctx.maxTokens) * 100)) : null;
      const ctxClass = pct !== null && pct >= 80 ? "is-danger" : pct !== null && pct >= 60 ? "is-warn" : "";
      const stateText =
        this.state === "tool_use" && this.toolName
          ? t.toolPrefix(this._localizedToolName(this.toolName))
          : t.states[this.state] || t.states.idle;
      const usageText = pct !== null ? `${formatTokens(total)} (${pct}%)` : `${formatTokens(total)} tok`;

      this.bubbleEl.classList.remove("is-speech");
      this.bubbleEl.innerHTML = `
        <span class="agy-pet-bubble-row">
          <span class="agy-pet-dot is-${this.state}"></span>
          <span>${stateText}</span>
          <span class="agy-pet-bubble-sep">·</span>
          <span class="agy-pet-bubble-ctx ${ctxClass}">${usageText}</span>
        </span>
      `;
      this._updatePopoverPlacement();
      this.bubbleEl.classList.add("is-visible");
    }

    _showSpeechBubble(text, duration = 2000) {
      clearTimeout(this._speechTimer);
      this._speechActive = true;
      this.bubbleEl.classList.add("is-speech");
      this.bubbleEl.textContent = text;
      this._updatePopoverPlacement();
      this.bubbleEl.classList.add("is-visible");

      this._speechTimer = setTimeout(() => {
        this._speechActive = false;
        if (this.isHovering && !this.isDialogOpen && !this.isDragging) {
          this._showBriefBubble();
        } else {
          this._hideBubble();
        }
      }, duration);
    }

    _hideBubble() {
      this.bubbleEl.classList.remove("is-visible");
    }

    toggleDialog() {
      if (this.isDialogOpen) {
        this.closeDialog();
      } else {
        this.openDialog();
      }
    }

    openDialog() {
      this.isDialogOpen = true;
      this._hideBubble();
      if (this.desktopMode) {
        this._postNative({ type: "dialogState", open: true });
      } else {
        this._updatePopoverPlacement();
      }
      this.stageEl.classList.add("is-dialog-open");
      this.dialogEl.classList.add("is-open");
      this._syncUI();
      requestAnimationFrame(() => this._notifyHitRects());
    }

    closeDialog() {
      const wasOpen = this.isDialogOpen;
      this.isDialogOpen = false;
      this.stageEl.classList.remove("is-dialog-open");
      this.dialogEl.classList.remove("is-open");
      if (this.desktopMode && wasOpen) {
        this._postNative({ type: "dialogState", open: false });
      }
      requestAnimationFrame(() => this._notifyHitRects());
    }

    setSkin(skinId) {
      if (!this.skins.some((s) => s.id === skinId)) return;
      this.prefs.skin = skinId;
      this._savePrefs();
      this._bounce();
      this._syncUI();
      this.onChange(this.getSnapshot());
    }

    setSize(px) {
      this._applySize(px, true);
      this._syncUI();
      this.onChange(this.getSnapshot());
    }

    _applySize(px, save = true) {
      const valid = SIZE_OPTIONS.some((s) => s.px === px) ? px : 76;
      this.prefs.size = valid;
      this.root.style.setProperty("--pet-size", `${valid}px`);
      if (save) this._savePrefs();
      if (this.desktopMode) {
        this._layoutDesktopAnchor();
      } else if (this._pos) {
        this._setPosition(this._pos.x, this._pos.y, save);
      }
    }

    setState(newState, meta = {}) {
      const t = this._t();
      clearTimeout(this._doneTimer);
      this.state = newState;
      this.toolName = meta.toolName || "";
      this.stageEl.setAttribute("data-state", newState);

      if (newState === "thinking") {
        this.stateBadgeEl.textContent = t.badgeThinking;
        this._clearIdleSleepTimer();
      } else if (newState === "tool_use") {
        this.stateBadgeEl.textContent = this._localizedToolName(this.toolName);
        this._clearIdleSleepTimer();
      } else if (newState === "error") {
        this.stateBadgeEl.textContent = "!";
        this._showSpeechBubble(t.errorBubble, 2200);
        this._resetIdleSleepTimer();
      } else if (newState === "sleep") {
        this.stateBadgeEl.textContent = "zZz";
      } else if (newState === "done") {
        this.happyOverrideUntil = Date.now() + 1350;
        this._bounce();
        this._spawnParticle("star");
        setTimeout(() => this._spawnParticle("star"), 120);
        this._doneTimer = setTimeout(() => {
          if (this.state === "done") this.setState("idle");
        }, 1400);
      } else {
        this._resetIdleSleepTimer();
      }

      this._syncUI();
      if (this.isHovering && !this.isDialogOpen && !this._speechActive) {
        this._showBriefBubble();
      }
      this.onChange(this.getSnapshot());
    }

    _ensureConversation(id, defaults = {}) {
      if (!this.conversations.has(id)) {
        this.conversations.set(id, {
          id,
          title: defaults.title || id.slice(0, 8),
          model: defaults.model || "Gemini 4",
          inputTokens: defaults.inputTokens || 0,
          cacheReadTokens: defaults.cacheReadTokens || 0,
          outputTokens: defaults.outputTokens || 0,
          maxTokens: resolveMaxTokens(defaults.model, defaults.maxTokens),
        });
      }
      return this.conversations.get(id);
    }

    switchConversation(conversationId, info = {}) {
      const prevId = this.activeConversationId;
      this.activeConversationId = conversationId;
      const ctx = this._ensureConversation(conversationId, info);
      if (info.title) ctx.title = info.title;
      if (info.model) {
        ctx.model = info.model;
        ctx.maxTokens = resolveMaxTokens(info.model, info.maxTokens);
      }
      if (typeof info.inputTokens === "number") ctx.inputTokens = info.inputTokens;
      if (typeof info.cacheReadTokens === "number") ctx.cacheReadTokens = info.cacheReadTokens;
      if (typeof info.outputTokens === "number") ctx.outputTokens = info.outputTokens;

      if (prevId !== conversationId) {
        this._syncUI();
        if (this.isHovering && !this.isDialogOpen && !this._speechActive) {
          this._showBriefBubble();
        }
      }
      this.onChange(this.getSnapshot());
    }

    updateContextUsage(patch = {}) {
      const targetId = patch.conversationId || this.activeConversationId;
      if (targetId !== this.activeConversationId) {
        this.switchConversation(targetId, patch);
      }
      const ctx = this.getActiveContext();
      if (patch.title) ctx.title = patch.title;
      if (patch.model) {
        ctx.model = patch.model;
        ctx.maxTokens = resolveMaxTokens(patch.model, patch.maxTokens);
      }
      if (typeof patch.inputTokens === "number") ctx.inputTokens = Math.max(0, patch.inputTokens);
      if (typeof patch.cacheReadTokens === "number") ctx.cacheReadTokens = Math.max(0, patch.cacheReadTokens);
      if (typeof patch.outputTokens === "number") ctx.outputTokens = Math.max(0, patch.outputTokens);

      const total = ctx.inputTokens + ctx.cacheReadTokens;
      const pct = ctx.maxTokens ? (total / ctx.maxTokens) * 100 : 0;
      if (pct >= 80 && !ctx._warned80) {
        ctx._warned80 = true;
        this._showSpeechBubble(this._t().ctxWarnBubble, 2600);
      } else if (pct < 80) {
        ctx._warned80 = false;
      }

      this._syncUI();
      if (this.isHovering && !this.isDialogOpen && !this._speechActive) {
        this._showBriefBubble();
      }
      this.onChange(this.getSnapshot());
    }

    resetCurrentContext() {
      const ctx = this.getActiveContext();
      ctx.inputTokens = 0;
      ctx.cacheReadTokens = 0;
      ctx.outputTokens = 0;
      ctx._warned80 = false;
      this._syncUI();
      this.onChange(this.getSnapshot());
    }

    applyHookEvent(payload = {}) {
      if (payload.conversationId) {
        this.switchConversation(payload.conversationId, {
          title: payload.title,
          model: payload.model,
        });
      }
      if (
        typeof payload.inputTokens === "number" ||
        typeof payload.cacheReadTokens === "number" ||
        typeof payload.outputTokens === "number"
      ) {
        this.updateContextUsage(payload);
      }

      switch (payload.hookEventName) {
        case "PreInvocation":
          this.setState("thinking");
          break;
        case "PreToolUse":
          this.setState("tool_use", { toolName: payload.toolName || "work" });
          break;
        case "PostToolUse":
          if (payload.error) {
            this.setState("error");
          } else {
            this.setState("thinking");
          }
          break;
        case "Stop":
          if (payload.error || payload.terminationReason === "ERROR") {
            this.setState("error");
          } else {
            this.setState("done");
          }
          break;
        case "SessionStart":
          this.resetCurrentContext();
          this.setState("idle");
          break;
        default:
          break;
      }
    }

    getActiveContext() {
      return this._ensureConversation(this.activeConversationId);
    }

    getSnapshot() {
      return {
        state: this.state,
        skin: this.prefs.skin,
        size: this.prefs.size,
        lang: this.lang,
        conversationId: this.activeConversationId,
        context: { ...this.getActiveContext() },
      };
    }

    _renderSprite() {
      const skin = this._currentSkin();
      if (!skin) return;
      const now = Date.now();
      let frame = "idle";

      if (this.isDragging || this.isParachuting) {
        frame = this.dragAltFrame ? "drag_2" : "drag_1";
      } else if (now < this.happyOverrideUntil) {
        frame = "happy";
      } else if (this.state === "thinking" || this.state === "tool_use") {
        if (this.isBlinking) {
          frame = "work_blink";
        } else {
          frame = this.workAltFrame ? "work_alt" : "work";
        }
      } else if (this.state === "sleep") {
        frame = "sleep";
      } else if (this.state === "error") {
        frame = "error";
      } else {
        frame = this.isBlinking ? "blink" : "idle";
      }

      const nextSrc = this._spriteUrl(skin.id, frame);
      if (this.spriteEl.getAttribute("src") !== nextSrc) {
        this.spriteEl.setAttribute("src", nextSrc);
      }
    }

    _syncUI() {
      const skin = this._currentSkin();
      if (!skin) return;
      const t = this._t();
      this._renderSprite();

      this.avatarEl.src = this._spriteUrl(skin.id, "idle");
      this.nameEl.textContent = this._skinName(skin);
      this.statusPillEl.textContent =
        this.state === "tool_use" && this.toolName
          ? t.toolPrefix(this._localizedToolName(this.toolName))
          : t.states[this.state] || t.states.idle;

      this.skinTagEl.textContent = this._skinTag(skin);
      this.skinGridEl.querySelectorAll(".agy-skin-btn").forEach((btn) => {
        btn.classList.toggle("is-active", btn.dataset.skin === skin.id);
      });

      this.sizeValEl.textContent = `${this.prefs.size}px`;
      this.sizeBtns.forEach((btn) => {
        btn.classList.toggle("is-active", Number(btn.dataset.size) === this.prefs.size);
      });

      const ctx = this.getActiveContext();
      const total = ctx.inputTokens + ctx.cacheReadTokens;
      const pct = ctx.maxTokens ? Math.min(100, Math.round((total / ctx.maxTokens) * 100)) : null;
      const level = pct !== null && pct >= 80 ? "is-danger" : pct !== null && pct >= 60 ? "is-warn" : "is-ok";

      this.modelTagEl.textContent = ctx.model || "Unknown";
      this.ctxMainEl.textContent = ctx.maxTokens
        ? `${formatTokens(total)} / ${formatTokens(ctx.maxTokens)}`
        : `${formatTokens(total)} tokens`;

      this.ctxPctEl.textContent = pct !== null ? `${pct}%` : t.exactLabel;
      this.ctxPctEl.className = `agy-ctx-pct ${level}`;

      const filledSegs = pct !== null ? Math.min(10, Math.max(total > 0 ? 1 : 0, Math.round(pct / 10))) : 0;
      this.ctxSegs.forEach((seg, idx) => {
        seg.className = "agy-ctx-seg";
        if (idx < filledSegs) {
          seg.classList.add("is-filled", level);
        }
      });

      this.ctxBreakdownEl.textContent = t.breakdown(formatTokens(ctx.inputTokens), formatTokens(ctx.cacheReadTokens));
      this.ctxOutEl.textContent = t.output(formatTokens(ctx.outputTokens));

      const isHigh = pct !== null && pct >= 80;
      this.ctxAlertEl.classList.toggle("is-visible", isHigh);
      this.stageEl.classList.toggle("is-ctx-high", isHigh);
    }

    _startAnimLoops() {
      const scheduleBlink = () => {
        const delay = 3000 + Math.random() * 2800;
        this._blinkTimer = setTimeout(() => {
          if (this.state !== "sleep" && this.state !== "error" && Date.now() >= this.happyOverrideUntil) {
            this.isBlinking = true;
            this._renderSprite();
            setTimeout(() => {
              this.isBlinking = false;
              this._renderSprite();
            }, 145);
          }
          scheduleBlink();
        }, delay);
      };
      scheduleBlink();

      this._workAnimTimer = setInterval(() => {
        if (this.state === "thinking" || this.state === "tool_use") {
          this.workAltFrame = !this.workAltFrame;
          this._renderSprite();
        }
      }, 340);

      this._resetIdleSleepTimer();
    }

    _resetIdleSleepTimer() {
      this._clearIdleSleepTimer();
      this._idleSleepTimer = setTimeout(() => {
        if (this.state === "idle" && !this.isDialogOpen && !this.isDragging) {
          this.setState("sleep");
        }
      }, 45000);
    }

    _clearIdleSleepTimer() {
      clearTimeout(this._idleSleepTimer);
    }
  }

  global.AntigravityNekoPet = AntigravityNekoPet;
  global.AntigravityCatPet = AntigravityNekoPet;
})(window);
