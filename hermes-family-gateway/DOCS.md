# Hermes Family Gateway — details

Fork of [`laris-co/hermes-haos-addons/hermes-gateway`](https://github.com/laris-co/hermes-haos-addons)
(v1.0.2), adapted as an **isolated family assistant**:

- Same digest-pinned upstream image: `nousresearch/hermes-agent@sha256:143bdb...a0495`
- `HERMES_HOME=/data` (persistent, backed-up Supervisor volume)
- **Family hardening block** in `run.sh`, idempotent on every boot:
  - Writes a bilingual kid-safe `SOUL.md` persona on first boot (family edits afterwards are preserved)
  - Disables dangerous/unneeded toolsets (terminal, file, coding, code_execution,
    computer_use, browser, delegation, image_gen, video*, x_search, kanban,
    debugging, project, session_search, cronjob, plus personal-service toolsets:
    whatsapp, discord, slack, mcp, spotify, todoist, github, google_workspace,
    homebox, finary, tuma250, pricewin)
  - Enables memory, STT (voice-note transcription), Edge TTS, caps `agent.max_turns` at 40
  - Best-effort install of the `homeassistant` plugin (activates once `HASS_TOKEN`/`HASS_URL` are provided via `extra_env`)
- Kept from upstream: options → env translation, stale `.env` credential repair,
  model-routing persistence bridge (`HERMES_INFERENCE_PROVIDER`/`HERMES_INFERENCE_MODEL` → `config.yaml`)

## Options

| Option | Purpose |
|---|---|
| `openrouter_api_key` | Family OpenRouter key — **use a dedicated key with a spend limit**, not a personal key |
| `telegram_bot_token` | BotFather token for the family Telegram bot |
| `telegram_allowed_users` | Comma-separated numeric Telegram user IDs of family members |
| `gateway_allow_all_users` | false — keep the allowlist on |
| `api_server_enabled` | true = OpenAI-compatible API server on :8642 (for HA Assist) |
| `api_server_key` | Bearer for that API server (generate with `openssl rand -hex 24`) |
| `whatsapp_enabled` | true = WhatsApp bot channel on a **dedicated family number** (bot mode; unknown DM senders are dropped bridge-side, groups off) |
| `whatsapp_allowed_users` | Comma-separated phone numbers (digits only) who may DM the bot, e.g. `250780403596` |
| `whatsapp_pair_window_seconds` | Pairing window for the first QR link (default 600, max 7200). While enabled-but-unpaired, each add-on start runs a bounded pair-only bridge; the QR JSON lines are visible via `ha apps logs` |
| `whatsapp_group_policy` | `disabled` (default) / `allowlist` / `open` — group intake gate |
| `whatsapp_group_allowed_users` | Comma-separated group JIDs (digits before `@g.us`) the bot participates in. Discover a group's JID from the add-on logs: any group message rejected while un-listed logs `group_policy_rejected` with the full chat id |
| `whatsapp_require_mention` | true (default) — in groups, only reply to @mentions, replies to the bot, `/` commands, or `whatsapp_mention_patterns` matches. DMs are unaffected |
| `whatsapp_mention_patterns` | Regex patterns (case-insensitive) that count as a mention, default `nestor` |
| `extra_env` | KEY=VALUE pairs (model routing, HASS_TOKEN, HASS_URL, …) |

### WhatsApp first link

The gateway never starts an unpaired bridge, so pairing is bootstrapped from
`run.sh`: when enabled and unpaired, a bounded `bridge.js --pair-only --pair-json`
run starts alongside the gateway and its QR lines land in the add-on logs.
Scan from the phone that owns the dedicated family number
(Settings → Linked devices → Link a device). After a successful scan the
add-on logs `WhatsApp paired (creds.json written...)`; restart the add-on once
to bring the channel up. Later re-pairs (dead session): move
`/data/platforms/whatsapp/session` aside and restart.

Recommended `extra_env`:

```yaml
- HERMES_INFERENCE_PROVIDER=openrouter
- HERMES_INFERENCE_MODEL=z-ai/glm-5.3-flash
- HASS_URL=http://172.30.32.1:8123
- HASS_TOKEN=<long-lived HA token>   # add once created
```

## Suggested Assist wiring (Home Assistant side)

- **Fast tier:** Assist pipeline → Speech-to-Phrase (commands, offline) or faster-whisper (open speech) + Piper TTS.
- **Deep tier:** *OpenAI Conversation* integration → `http://<beelink>:8642/v1`, model `hermes-agent`, API key = `api_server_key`. Expect 10–30s agent turns.
