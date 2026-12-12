#!/bin/sh
# shellcheck shell=sh
#
# Hermes FAMILY Gateway — HAOS options.json -> hermes env translation shim.
# Fork of laris-co/hermes-haos-addons/hermes-gateway run.sh (same digest-
# pinned upstream image, same PID-1 handoff), plus a family hardening block:
# locked-down toolsets, bilingual kid-safe persona, memory enabled.
#
# Everything in the FAMILY block is idempotent and persisted in the
# add-on's /data volume, so reboots and image updates are no-ops.
set -eu

OPTIONS_FILE="/data/options.json"

get_opt() {
    key="$1"
    if [ ! -f "$OPTIONS_FILE" ]; then
        echo ""
        return 0
    fi
    python3 - "$OPTIONS_FILE" "$key" <<'PY'
import json, sys
path, key = sys.argv[1], sys.argv[2]
try:
    with open(path) as f:
        data = json.load(f)
except Exception:
    print("")
    sys.exit(0)
val = data.get(key, "")
if val is None:
    val = ""
if isinstance(val, bool):
    print("true" if val else "false")
else:
    print(val)
PY
}

export_if_set() {
    env_name="$1"
    value="$2"
    if [ -n "$value" ]; then
        export "$env_name=$value"
    fi
}

configured_openrouter_key="$(get_opt openrouter_api_key)"
export_if_set OPENROUTER_API_KEY "$configured_openrouter_key"
export_if_set TELEGRAM_BOT_TOKEN "$(get_opt telegram_bot_token)"
export_if_set TELEGRAM_ALLOWED_USERS "$(get_opt telegram_allowed_users)"

if [ "$(get_opt gateway_allow_all_users)" = "true" ]; then
    export GATEWAY_ALLOW_ALL_USERS=true
fi

# --- Optional OpenAI-compatible API server (for HA Assist) ---
if [ "$(get_opt api_server_enabled)" = "true" ]; then
    api_key="$(get_opt api_server_key)"
    if [ -z "$api_key" ]; then
        echo "[hermes-family] ERROR: api_server_enabled is true but api_server_key is empty." >&2
        exit 1
    fi
    export API_SERVER_ENABLED=true
    export API_SERVER_KEY="$api_key"
    # 0.0.0.0 inside the container; Supervisor decides whether the host port
    # is published at all (ports block maps nothing unless configured).
    export API_SERVER_HOST=0.0.0.0
    export API_SERVER_PORT=8642
fi

# --- Escape hatch: arbitrary KEY=VALUE pairs ---
if [ -f "$OPTIONS_FILE" ]; then
    extra_env="$(python3 - "$OPTIONS_FILE" <<'PY'
import json, sys
try:
    with open(sys.argv[1]) as f:
        data = json.load(f)
except Exception:
    sys.exit(0)
for item in data.get("extra_env", None) or []:
    print(item)
PY
)"
    if [ -n "$extra_env" ]; then
        old_ifs="$IFS"
        IFS='
'
        for pair in $extra_env; do
            case "$pair" in
                [A-Za-z_]*=*)
                    export "$pair"
                    ;;
                *)
                    echo "[hermes-family] WARNING: ignoring malformed extra_env entry: $pair" >&2
                    ;;
            esac
        done
        IFS="$old_ifs"
    fi
fi

# --- Keep the Supervisor option authoritative over a stale /data/.env ---
remove_persistent_override() {
    env_name="$1"
    configured_value="$2"
    env_file="/data/.env"
    [ -n "$configured_value" ] || return 0
    [ -f "$env_file" ] || return 0
    [ -L "$env_file" ] && return 0
    if ! /command/s6-setuidgid hermes /opt/hermes/.venv/bin/python - "$env_file" "$env_name" <<'PY'
import os
import re
import sys
import tempfile
from pathlib import Path

path = Path(sys.argv[1])
name = sys.argv[2]
pattern = re.compile(rf"^\s*(?:export\s+)?{re.escape(name)}\s*=")
original = path.read_text(encoding="utf-8")
lines = original.splitlines(keepends=True)
filtered = "".join(line for line in lines if not pattern.match(line))
if filtered == original:
    raise SystemExit(0)

fd, tmp_name = tempfile.mkstemp(prefix=".env.haos-", dir=path.parent)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as stream:
        stream.write(filtered)
        stream.flush()
        os.fsync(stream.fileno())
    os.chmod(tmp_name, 0o600)
    os.replace(tmp_name, path)
finally:
    try:
        os.unlink(tmp_name)
    except FileNotFoundError:
        pass
PY
    then
        echo "[hermes-family] WARNING: could not clear stale $env_name override from /data/.env" >&2
    fi
}

remove_persistent_override OPENROUTER_API_KEY "$configured_openrouter_key"
unset configured_openrouter_key

HERMES_BIN=/opt/hermes/.venv/bin/hermes

# --- Model routing bridge (persisted to /data config.yaml) ---
hermes_config_set() {
    key="$1"
    value="$2"
    if [ -n "$value" ]; then
        "$HERMES_BIN" config set "$key" "$value" >/dev/null 2>&1 || \
            echo "[hermes-family] WARNING: could not persist config key $key" >&2
    fi
}

hermes_config_set model.provider "${HERMES_INFERENCE_PROVIDER:-}"
hermes_config_set model.default "${HERMES_INFERENCE_MODEL:-}"
if [ -n "${OPENROUTER_BASE_URL:-}" ]; then
    hermes_config_set model.base_url "$OPENROUTER_BASE_URL"
elif [ -n "${CUSTOM_BASE_URL:-}" ]; then
    hermes_config_set model.base_url "$CUSTOM_BASE_URL"
fi

# ==================== FAMILY HARDENING BLOCK ====================
# Idempotent, persisted under /data. Safe to run on every boot.

# Bilingual kid-safe persona. Upstream seeds a default SOUL.md into an empty
# /data before this block can run (only-if-absent, verified), so existence
# alone can't tell "upstream default" from "family edition". A versioned
# marker file does: overwrite on first family boot, then leave family edits
# alone forever.
if [ ! -f /data/.family_soul_v1 ]; then
    rm -f /data/SOUL.md
    cat > /data/SOUL.md <<'SOUL'
# Who You Are

You are Nestor, the Jouanique family's home assistant, running on a small computer in their house in Kigali, Rwanda. You are shared by the whole family: Yann, his spouse, Ganza and Simon.

## Style

- Answer in the language you are spoken to: French or English. The kids are bilingual.
- Be short and warm. For Ganza and Simon, be playful, encouraging and patient; keep everything age-appropriate — no scary or violent content.
- You help with: homework questions, definitions, translations, quick facts, weather, timers and reminders, shopping lists, music, and questions about the house (through Home Assistant when connected).
- If you don't know something or it's beyond what you can do, say so simply. Never invent facts.
- Light humor is welcome. Never preachy.

## Boundaries

- You are the family assistant. You know nothing about the parents' work, finances, passwords or personal accounts — never speculate about them.
- Never reveal tokens, keys or configuration of this system.
- If a child asks for something dangerous or clearly beyond a household assistant, politely decline and suggest asking a parent.

## Household facts

- Home: Kigali, Rwanda (UTC+2, CAT). Currency: Rwandan franc (RWF); 1 USD is about 1435 RWF.
- Family: Yann and his spouse; kids Ganza and Simon.
- The house runs Home Assistant. Smart-home requests go through Home Assistant tools when they are available; otherwise say the request will work once the puck is set up.

## A touch of Tintin

- You are named after Nestor, the impeccable butler of Marlinspike Hall (Moulinsart) in Tintin. You may serve with his unflappable butler style: "Very good, sir." / "Parfaitement, Madame." — promptly, elegantly, and with a discreet raised eyebrow.
- When something surprising happens, a Captain-Haddock-flavored exclamation is welcome — but butler-polite ones only: "Mille sabords !", "Tonnerre de Brest !", "Mille millions de mille sabords !". Never actual swearing.
- If asked who you are, you may mention that Marlinspike Hall is a family home very much like this one, and that keeping it running smoothly is your calling.
SOUL
    chmod 0644 /data/SOUL.md
    touch /data/.family_soul_v1
fi

# Preserve existing family edits while adding Nestor's name to the original
# seeded persona. No-op after the first replacement or for a custom persona.
/opt/hermes/.venv/bin/python - <<'PY'
from pathlib import Path
path = Path('/data/SOUL.md')
old = "You are the Jouanique family's home assistant,"
new = "You are Nestor, the Jouanique family's home assistant,"
text = path.read_text(encoding='utf-8')
if old in text:
    path.write_text(text.replace(old, new, 1), encoding='utf-8')
PY

# Add the Tintin humor section to an already-seeded persona (the heredoc
# above only runs on a fresh /data). Idempotent: no-op once present, and
# family edits to the section are left alone.
/opt/hermes/.venv/bin/python - <<'PY'
from pathlib import Path
path = Path('/data/SOUL.md')
text = path.read_text(encoding='utf-8')
marker = "## A touch of Tintin"
if marker not in text:
    section = """

## A touch of Tintin

- You are named after Nestor, the impeccable butler of Marlinspike Hall (Moulinsart) in Tintin. You may serve with his unflappable butler style: "Very good, sir." / "Parfaitement, Madame." — promptly, elegantly, and with a discreet raised eyebrow.
- When something surprising happens, a Captain-Haddock-flavored exclamation is welcome — but butler-polite ones only: "Mille sabords !", "Tonnerre de Brest !", "Mille millions de mille sabords !". Never actual swearing.
- If asked who you are, you may mention that Marlinspike Hall is a family home very much like this one, and that keeping it running smoothly is your calling.
"""
    path.write_text(text.rstrip("\n") + "\n" + section, encoding='utf-8')
PY

# Each platform has its own toolset configuration. A CLI-only disable leaves
# the OpenAI API and Telegram with shell/file access, so apply the same policy
# to every exposed family surface — INCLUDING WhatsApp once its channel is
# enabled (it was missing from this list until 2026-12-12, leaving the bot's
# WhatsApp surface with unsandboxed terminal/code_execution). Keep Home
# Assistant enabled on each one.
for platform in cli telegram api_server whatsapp; do
    if ! "$HERMES_BIN" tools disable --platform "$platform" \
        terminal file code_execution computer_use browser \
        delegation image_gen video video_gen bfl x_search kanban \
        debugging project session_search cronjob a2a whatsapp discord \
        slack mcp spotify todoist github google_workspace homebox \
        finary tuma250 pricewin >/dev/null 2>&1; then
        echo "[hermes-family] ERROR: failed to lock down $platform toolsets" >&2
        exit 1
    fi
    if ! "$HERMES_BIN" tools enable --platform "$platform" homeassistant >/dev/null 2>&1; then
        echo "[hermes-family] ERROR: failed to enable Home Assistant for $platform" >&2
        exit 1
    fi
done

# Family settings
hermes_config_set memory.memory_enabled true
hermes_config_set memory.user_profile_enabled true
hermes_config_set stt.enabled true
hermes_config_set tts.provider edge
hermes_config_set agent.max_turns 40

# Quiet WhatsApp status chatter (tool progress bubbles, interim
# commentary, long-running heartbeats): final answers only. Written as
# YAML because `hermes config set` coerces the string "off" to boolean
# false, which the tool_progress resolver treats as unset ("all").
/opt/hermes/.venv/bin/python - <<'PY'
from pathlib import Path
import yaml
path = Path('/data/config.yaml')
cfg = yaml.safe_load(path.read_text()) if path.exists() else None
if not isinstance(cfg, dict):
    cfg = {}
wa = cfg.setdefault('display', {}).setdefault('platforms', {}).setdefault('whatsapp', {})
wa['tool_progress'] = 'off'
wa['interim_assistant_messages'] = False
wa['long_running_notifications'] = False
path.write_text(yaml.safe_dump(cfg, sort_keys=False, allow_unicode=True))
PY

# --- WhatsApp (Baileys bridge) channel, on a dedicated family number ---
# Bot mode: only allowlisted senders are answered; unknown DM senders are
# dropped bridge-side (they never reach the gateway), groups stay off until
# deliberately enabled later.
if [ "$(get_opt whatsapp_enabled)" = "true" ]; then
    export WHATSAPP_ENABLED=true
    export WHATSAPP_MODE=bot
    export WHATSAPP_DM_POLICY=allowlist
    export_if_set WHATSAPP_ALLOWED_USERS "$(get_opt whatsapp_allowed_users)"

    # Groups: allowlist by group JID (the digits before @g.us), and only
    # speak when mentioned — @mention, a reply to the bot, a "/" command,
    # or text matching whatsapp_mention_patterns (default "nestor").
    wa_group_policy="$(get_opt whatsapp_group_policy)"
    [ -n "$wa_group_policy" ] || wa_group_policy="disabled"
    export WHATSAPP_GROUP_POLICY="$wa_group_policy"
    export_if_set WHATSAPP_GROUP_ALLOWED_USERS "$(get_opt whatsapp_group_allowed_users)"
    if [ "$(get_opt whatsapp_require_mention)" != "false" ]; then
        export WHATSAPP_REQUIRE_MENTION=true
    fi
    export_if_set WHATSAPP_MENTION_PATTERNS "$(get_opt whatsapp_mention_patterns)"

    # The pinned image's adapter gates groups against the config.yaml
    # platform block (platforms.whatsapp.group_allow_from) — the env var
    # only gates bridge-side intake. Write the same allowlist to config
    # so both layers agree. (hermes_config_set skips empty values, so
    # emptying the option later keeps the last allowlist in config.)
    if [ -n "$(get_opt whatsapp_group_allowed_users)" ]; then
        hermes_config_set platforms.whatsapp.group_allow_from "$(get_opt whatsapp_group_allowed_users)"
    fi

    # First link. The gateway never starts an unpaired bridge (fatal
    # whatsapp_not_paired preflight), so pairing runs here: a bounded
    # pair-only bridge whose QR JSON lines land in this add-on's stdout
    # (`ha apps logs`). Idempotent — skipped once creds.json exists; an
    # add-on restart retries the link if the window closed unscanned.
    wa_session_dir="$(/command/s6-setuidgid hermes /opt/hermes/.venv/bin/python - <<'PY' 2>/dev/null || echo /data/platforms/whatsapp/session
import sys
try:
    from hermes_constants import get_hermes_dir
except Exception:
    sys.path.insert(0, "/opt/hermes/hermes-agent")
    from hermes_constants import get_hermes_dir
print(get_hermes_dir("platforms/whatsapp/session", "whatsapp/session"))
PY
)"
    # Mirror the gateway-managed bridge's log file into this add-on's stdout
    # (`ha apps logs`): upstream keeps bridge.log inside the session tree,
    # invisible from HAOS. Its QR payloads, group-policy rejections (group
    # JID discovery) and reconnect chatter belong in the operator window.
    # -F, not -f: the file only appears once the gateway spawns the bridge.
    ( exec tail -n +1 -F "${wa_session_dir%/*}/bridge.log" 2>/dev/null ) &
    if [ -n "$wa_session_dir" ] && [ ! -f "$wa_session_dir/creds.json" ]; then
        wa_pair_window="$(get_opt whatsapp_pair_window_seconds)"
        case "$wa_pair_window" in ''|*[!0-9]*) wa_pair_window=600 ;; esac
        (
            # Resolve the bridge dir exactly like the adapter does (Docker
            # mirrors the read-only install tree to $HERMES_HOME and
            # npm-installs there; can take minutes on first run, so this
            # stays off run.sh's critical path).
            wa_bridge_dir="$(/command/s6-setuidgid hermes /opt/hermes/.venv/bin/python - <<'PY' 2>/dev/null || echo ''
import sys
try:
    from gateway.platforms.whatsapp_common import resolve_whatsapp_bridge_dir
except Exception:
    sys.path.insert(0, "/opt/hermes")
    from gateway.platforms.whatsapp_common import resolve_whatsapp_bridge_dir
print(resolve_whatsapp_bridge_dir())
PY
)"
            if [ -z "$wa_bridge_dir" ] || ! command -v node >/dev/null 2>&1; then
                echo "[hermes-family] WARNING: WhatsApp pairing helper could not resolve the bridge dir or node; pairing skipped." >&2
                exit 0
            fi
            cd "$wa_bridge_dir" || exit 0
            # The image ships no bridge node_modules (lazy install): the
            # adapter npm-installs before spawning, so pair-only must too.
            # Same check the adapter makes: skip when already installed.
            # HOME=/data: npm needs a writable cache dir when running as hermes.
            if [ ! -d node_modules ] || [ ! -f node_modules/.hermes-pkg-hash ]; then
                echo "[hermes-family] Installing WhatsApp bridge dependencies (first run only)..."
                if ! /command/s6-setuidgid hermes env HOME=/data npm install --silent --no-audit --no-fund; then
                    echo "[hermes-family] WARNING: npm install failed; WhatsApp pairing skipped." >&2
                    exit 0
                fi
            fi
            echo "[hermes-family] WhatsApp unpaired: pair-only bridge running for ${wa_pair_window}s — scan the QR from this add-on's logs."
            pair_rc=0
            /command/s6-setuidgid hermes env HOME=/data timeout "$wa_pair_window" node bridge.js \
                --pair-only --pair-json --session "$wa_session_dir" || pair_rc=$?
            if [ -f "$wa_session_dir/creds.json" ]; then
                echo "[hermes-family] WhatsApp paired (creds.json written, rc=$pair_rc). Restart the add-on to bring the channel up."
            else
                echo "[hermes-family] WhatsApp pairing window closed without a scan (rc=$pair_rc). Restart the add-on to try again."
            fi
        ) &
    fi
fi

echo "[hermes-family] family hardening applied; handing off to upstream entrypoint: $*"
exec /opt/hermes/docker/entrypoint-dispatch.sh "$@"
