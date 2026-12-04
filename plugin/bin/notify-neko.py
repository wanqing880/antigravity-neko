#!/usr/bin/env python3
"""
Antigravity Neko — Zero-token passive lifecycle hook bridge.

Reads hook JSON from stdin, extracts exact token usage from the tail of
transcript.jsonl (if present), atomically writes ~/.antigravity-neko/state.json,
and prints {} so it never blocks Antigravity or injects any prompt tokens.
"""

import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

STATE_DIR = Path.home() / ".antigravity-neko"
STATE_FILE = STATE_DIR / "state.json"
PID_FILE = STATE_DIR / "neko.pid"
APP_PATH_FILE = STATE_DIR / "app_path.txt"
MUTED_AGY_PID_FILE = STATE_DIR / "muted_agy_pid.txt"
LAUNCH_COOLDOWN_FILE = STATE_DIR / "last_launch.ts"


def is_pid_alive(pid: int) -> bool:
    if pid <= 0:
        return False
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    except Exception:
        return False


def ensure_neko_running() -> None:
    """Silently auto-launch AntigravityNeko.app when Antigravity fires hooks (unless manually quit for this session)."""
    try:
        if PID_FILE.is_file():
            neko_pid = int(PID_FILE.read_text(encoding="utf-8").strip() or "0")
            if is_pid_alive(neko_pid):
                return

        if MUTED_AGY_PID_FILE.is_file():
            muted_pid = int(MUTED_AGY_PID_FILE.read_text(encoding="utf-8").strip() or "0")
            if is_pid_alive(muted_pid):
                return
            MUTED_AGY_PID_FILE.unlink(missing_ok=True)

        now = time.time()
        if LAUNCH_COOLDOWN_FILE.is_file():
            last_ts = float(LAUNCH_COOLDOWN_FILE.read_text(encoding="utf-8").strip() or "0")
            if now - last_ts < 6.0:
                return

        app_path = ""
        if APP_PATH_FILE.is_file():
            app_path = APP_PATH_FILE.read_text(encoding="utf-8").strip()

        if app_path and Path(app_path).exists():
            STATE_DIR.mkdir(parents=True, exist_ok=True)
            LAUNCH_COOLDOWN_FILE.write_text(str(now), encoding="utf-8")
            subprocess.Popen(
                ["open", "-g", app_path],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
    except Exception:
        pass


def clean_title(text: str) -> str:
    if not text:
        return ""
    cleaned = re.sub(r"<[^>]+>", " ", text)
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    if len(cleaned) > 20:
        return cleaned[:20] + "…"
    return cleaned


def read_transcript_tail(path_str: str) -> dict:
    """Read last 64KB of transcript.jsonl to extract latest exact token counts and model."""
    result = {}
    if not path_str:
        return result
    try:
        p = Path(path_str)
        if not p.is_file():
            return result
        size = p.stat().st_size
        read_bytes = min(size, 65536)
        with p.open("rb") as f:
            f.seek(size - read_bytes)
            chunk = f.read(read_bytes).decode("utf-8", errors="ignore")
        for line in reversed(chunk.splitlines()):
            line = line.strip()
            if not line or not line.startswith("{"):
                continue
            try:
                obj = json.loads(line)
            except Exception:
                continue
            if obj.get("type") == "PLANNER_RESPONSE" and "input_tokens" in obj:
                result["inputTokens"] = int(obj.get("input_tokens") or 0)
                result["cacheReadTokens"] = int(obj.get("cache_read_tokens") or 0)
                result["outputTokens"] = int(obj.get("output_tokens") or 0)
                if obj.get("model"):
                    result["model"] = str(obj["model"])
                break
    except Exception:
        pass
    return result


def load_prev_state() -> dict:
    try:
        if STATE_FILE.is_file():
            return json.loads(STATE_FILE.read_text(encoding="utf-8"))
    except Exception:
        pass
    return {}


def main() -> None:
    try:
        raw = sys.stdin.read()
        payload = json.loads(raw) if raw.strip() else {}
    except Exception:
        payload = {}

    try:
        hook_event = str(payload.get("hookEventName") or "")
        conv_id = str(payload.get("conversationId") or "")
        transcript_path = str(payload.get("transcriptPath") or "")
        model_name = str(payload.get("modelName") or "")
        last_user_input = str(payload.get("lastUserInput") or "")
        error_text = str(payload.get("error") or "")
        termination_reason = str(payload.get("terminationReason") or "")

        tool_name = ""
        tool_call = payload.get("toolCall")
        if isinstance(tool_call, dict):
            tool_name = str(tool_call.get("name") or "")

        prev = load_prev_state()
        same_conv = bool(conv_id and prev.get("conversationId") == conv_id)

        title = clean_title(last_user_input)
        if not title and same_conv:
            title = str(prev.get("title") or "")
        if not title and conv_id:
            title = conv_id[:8]

        usage = read_transcript_tail(transcript_path)
        if hook_event == "SessionStart":
            usage = {"inputTokens": 0, "cacheReadTokens": 0, "outputTokens": 0}

        state = {
            "hookEventName": hook_event,
            "conversationId": conv_id,
            "title": title,
            "model": usage.get("model") or model_name or (prev.get("model") if same_conv else ""),
            "toolName": tool_name,
            "inputTokens": usage.get("inputTokens", prev.get("inputTokens", 0) if same_conv else 0),
            "cacheReadTokens": usage.get("cacheReadTokens", prev.get("cacheReadTokens", 0) if same_conv else 0),
            "outputTokens": usage.get("outputTokens", prev.get("outputTokens", 0) if same_conv else 0),
            "error": error_text,
            "terminationReason": termination_reason,
            "transcriptPath": transcript_path,
            "updatedAt": time.time(),
        }

        STATE_DIR.mkdir(parents=True, exist_ok=True)
        tmp_path = STATE_DIR / f"state.{os.getpid()}.tmp"
        tmp_path.write_text(json.dumps(state, ensure_ascii=False), encoding="utf-8")
        os.replace(tmp_path, STATE_FILE)

        ensure_neko_running()
    except Exception:
        # Never block or fail Antigravity's agent loop under any circumstance
        pass

    sys.stdout.write("{}\n")
    sys.stdout.flush()


if __name__ == "__main__":
    main()
