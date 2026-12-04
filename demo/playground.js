/**
 * Antigravity Neko — Local Browser Playground
 * Simulates multi-conversation Antigravity chat sessions and lifecycle hooks.
 */

(function () {
  "use strict";

  const conversations = [
    {
      id: "conv-neko-hooks",
      title: "Zero-token hook sync",
      model: "Gemini 4",
      inputTokens: 12400,
      cacheReadTokens: 407600,
      outputTokens: 1460,
      maxTokens: 1000000,
      messages: [
        { role: "user", text: "Sync live status and exact token counts without injecting any context." },
        {
          role: "assistant",
          text: "Done! Passive lifecycle hooks stream transcript token metrics locally with 0 prompt token cost.",
        },
      ],
    },
    {
      id: "conv-high-context",
      title: "Large repo refactor",
      model: "Claude Sonnet",
      inputTokens: 14200,
      cacheReadTokens: 154200,
      outputTokens: 4310,
      maxTokens: 200000,
      messages: [
        { role: "user", text: "Trace all API handlers and refactor error serialization." },
        {
          role: "assistant",
          text: "Context is at 84% (168.4k / 200k). Notice the pixel cat sweat-drop warning recommending /compact.",
        },
      ],
    },
  ];

  let activeId = conversations[0].id;
  let runningTimer = null;

  const convListEl = document.getElementById("conv-list");
  const chatTitleEl = document.getElementById("chat-title");
  const chatSubtitleEl = document.getElementById("chat-subtitle");
  const chatStreamEl = document.getElementById("chat-stream");
  const composerInput = document.getElementById("composer-input");
  const sendBtn = document.getElementById("btn-send");

  const pet = new window.AntigravityNekoPet({
    anchorSelector: "#mock-composer",
    skinsUrl: "./assets/skins.json",
    onChange: (snap) => {
      document.querySelectorAll("[data-set-state]").forEach((btn) => {
        btn.classList.toggle("is-active", btn.dataset.setState === snap.state);
      });
      const c = conversations.find((x) => x.id === snap.conversationId);
      if (c && snap.context) {
        c.inputTokens = snap.context.inputTokens;
        c.cacheReadTokens = snap.context.cacheReadTokens;
        c.outputTokens = snap.context.outputTokens;
        renderSidebar();
      }
    },
  });

  function getActiveConv() {
    return conversations.find((c) => c.id === activeId) || conversations[0];
  }

  function renderSidebar() {
    convListEl.innerHTML = conversations
      .map((c) => {
        const total = c.inputTokens + c.cacheReadTokens;
        const pct = Math.min(100, Math.round((total / c.maxTokens) * 100));
        return `
          <button type="button" class="conv-item ${c.id === activeId ? "is-active" : ""}" data-conv-id="${c.id}">
            <div class="conv-item-title">${c.title}</div>
            <div class="conv-item-meta">
              <span>${c.model}</span>
              <span>${pct}%</span>
            </div>
          </button>`;
      })
      .join("");

    convListEl.querySelectorAll(".conv-item").forEach((btn) => {
      btn.addEventListener("click", () => selectConversation(btn.dataset.convId));
    });
  }

  function renderChat() {
    const conv = getActiveConv();
    chatTitleEl.textContent = conv.title;
    chatSubtitleEl.textContent = `${conv.model} · Per-conversation isolated context`;
    chatStreamEl.innerHTML = conv.messages
      .map((m) => `<div class="msg is-${m.role}">${m.text.replace(/</g, "&lt;")}</div>`)
      .join("");
    chatStreamEl.scrollTop = chatStreamEl.scrollHeight;
  }

  function selectConversation(id) {
    activeId = id;
    const conv = getActiveConv();
    renderSidebar();
    renderChat();
    pet.switchConversation(conv.id, {
      title: conv.title,
      model: conv.model,
      inputTokens: conv.inputTokens,
      cacheReadTokens: conv.cacheReadTokens,
      outputTokens: conv.outputTokens,
      maxTokens: conv.maxTokens,
    });
  }

  function createNewConversation() {
    const id = `conv-${Date.now().toString(36)}`;
    conversations.unshift({
      id,
      title: `New session ${conversations.length + 1}`,
      model: "Gemini 4",
      inputTokens: 0,
      cacheReadTokens: 0,
      outputTokens: 0,
      maxTokens: 1000000,
      messages: [
        { role: "assistant", text: "Fresh conversation initialized at 0 tokens." },
      ],
    });
    selectConversation(id);
    pet.applyHookEvent({ hookEventName: "SessionStart", conversationId: id, model: "Gemini 4" });
  }

  function simulateSend() {
    const text = composerInput.value.trim();
    if (!text) return;
    composerInput.value = "";

    const conv = getActiveConv();
    conv.messages.push({ role: "user", text });
    renderChat();

    clearTimeout(runningTimer);
    pet.applyHookEvent({ hookEventName: "PreInvocation", conversationId: conv.id, model: conv.model });

    const tools = ["read", "search", "edit", "command"];
    const pickedTool = tools[Math.floor(Math.random() * tools.length)];

    runningTimer = setTimeout(() => {
      pet.applyHookEvent({
        hookEventName: "PreToolUse",
        conversationId: conv.id,
        toolName: pickedTool,
      });

      runningTimer = setTimeout(() => {
        const prevTotal = conv.inputTokens + conv.cacheReadTokens;
        const addedInput = Math.round(6000 + Math.random() * 14000);
        const addedOut = Math.round(450 + Math.random() * 1200);
        if (prevTotal === 0) {
          conv.inputTokens = 14800 + addedInput;
          conv.cacheReadTokens = 0;
        } else {
          conv.cacheReadTokens = prevTotal + conv.outputTokens;
          conv.inputTokens = addedInput;
        }
        conv.outputTokens = addedOut;

        const isCompact = text.toLowerCase().includes("/compact");
        if (isCompact) {
          conv.inputTokens = 9600;
          conv.cacheReadTokens = 0;
          conv.outputTokens = 320;
        }

        conv.messages.push({
          role: "assistant",
          text: isCompact
            ? "Context compacted! Usage dropped cleanly back to ~9.6k tokens."
            : `Completed! Context usage synced to ${Math.round((conv.inputTokens + conv.cacheReadTokens) / 1000)}k tokens.`,
        });
        renderChat();
        renderSidebar();

        pet.applyHookEvent({
          hookEventName: "Stop",
          conversationId: conv.id,
          model: conv.model,
          inputTokens: conv.inputTokens,
          cacheReadTokens: conv.cacheReadTokens,
          outputTokens: conv.outputTokens,
        });
      }, 1300);
    }, 950);
  }

  document.querySelectorAll("[data-set-state]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const st = btn.dataset.setState;
      pet.setState(st, st === "tool_use" ? { toolName: "read" } : {});
    });
  });

  document.getElementById("btn-new-conv").addEventListener("click", createNewConversation);
  sendBtn.addEventListener("click", simulateSend);
  composerInput.addEventListener("keydown", (e) => {
    if (e.key === "Enter" && !e.shiftKey) {
      e.preventDefault();
      simulateSend();
    }
  });

  document.getElementById("btn-add-ctx").addEventListener("click", () => {
    const conv = getActiveConv();
    conv.cacheReadTokens += 80000;
    pet.updateContextUsage({
      conversationId: conv.id,
      inputTokens: conv.inputTokens,
      cacheReadTokens: conv.cacheReadTokens,
      outputTokens: conv.outputTokens,
    });
    renderSidebar();
  });

  document.getElementById("btn-high-ctx").addEventListener("click", () => {
    const conv = getActiveConv();
    const target = Math.round(conv.maxTokens * 0.85);
    conv.inputTokens = Math.round(target * 0.08);
    conv.cacheReadTokens = target - conv.inputTokens;
    pet.updateContextUsage({
      conversationId: conv.id,
      inputTokens: conv.inputTokens,
      cacheReadTokens: conv.cacheReadTokens,
      outputTokens: conv.outputTokens,
    });
    renderSidebar();
  });

  document.getElementById("btn-snap").addEventListener("click", () => pet.snapToAnchor(true));
  document.getElementById("btn-lang").addEventListener("click", () => pet.toggleLanguage());

  document.getElementById("btn-theme").addEventListener("click", () => {
    const cur = document.documentElement.getAttribute("data-theme") || "light";
    document.documentElement.setAttribute("data-theme", cur === "dark" ? "light" : "dark");
  });

  pet.init().then(() => {
    conversations.forEach((c) => {
      pet.switchConversation(c.id, {
        title: c.title,
        model: c.model,
        inputTokens: c.inputTokens,
        cacheReadTokens: c.cacheReadTokens,
        outputTokens: c.outputTokens,
        maxTokens: c.maxTokens,
      });
    });
    selectConversation(conversations[0].id);
    pet.snapToAnchor(false);
  });
})();
