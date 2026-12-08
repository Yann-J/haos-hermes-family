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
| `extra_env` | KEY=VALUE pairs (model routing, HASS_TOKEN, HASS_URL, …) |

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
