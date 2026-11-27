# AI Job Proctor — LiveKit Cloud version

This folder is the **pre-offline** version of AI Job Proctor, restored from git commit
`cb243b2` (the last commit before the local Whisper / Piper / Tamil-LLaMA conversion).
It uses **LiveKit Cloud** for WebRTC transport and LiveKit's inference gateway for
STT, LLM and TTS. The kiosk is only a microphone + speaker.

## What is already configured

| Setting | Value |
|---|---|
| LiveKit project | `testing-gci0hfci` (the `voicehire` project in `lk project list`) |
| `LIVEKIT_URL` | `wss://testing-gci0hfci.livekit.cloud` |
| `LIVEKIT_API_KEY` / `LIVEKIT_API_SECRET` | written into `.env` (gitignored) |
| Agent name | `voicehire-interview` |
| `LIVEKIT_AGENT_NAME_OVERRIDE` | `voicehire-interview` (must match `VOICE_AGENT_NAME`) |
| Backend callback | `http://localhost:4000/api/v1` with `AGENT_API_KEY` |

The database was bootstrapped and seeded with the three demo jobs:
**Factory Worker**, **Delivery Worker**, **Security Guard**.

## Start

Double-click **`AI Job Proctor (LiveKit Cloud)`** on the Desktop, or run:

```bat
F:\voicehire\scripts\start-all.cmd
```

Then open:

- Kiosk: http://localhost:5173
- Admin: http://localhost:5174
- API health: http://localhost:4000/healthz

Use **`http://localhost:5173`** (not the LAN IP) for the kiosk: browsers only allow
microphone capture on secure origins, and `localhost` is treated as secure.

## Check the voice agent

`F:\voicehire\agent.log` should contain a line like:

```
INFO registered worker
... "agent_name": "voicehire-interview", "url": "wss://testing-gci0hfci.livekit.cloud"
```

If the worker registers but the interview has no audio, the LiveKit project is out of
inference credits. Add credits in the LiveKit Cloud dashboard (Project → Usage/Billing).
The agent uses these models by default:

- STT `speechmatics/linden-1` (`ta`)
- LLM `google/gemini-2.5-flash`
- TTS `cartesia/sonic-3`

Override them with `VOICE_STT_MODEL`, `VOICE_LLM_MODEL`, `VOICE_TTS_MODEL` in `.env`.

## Verified end-to-end (2026-11-27)

- `agent.log` registered the worker as `voicehire-interview` on
  `wss://testing-gci0hfci.livekit.cloud` (region: India South).
- `node scripts/kiosk-livekit-test.mjs` opened the kiosk with Chrome's fake microphone,
  stubbed the face gate, connected to LiveKit Cloud, and the agent spoke the Tamil greeting
  and the language prompt. The kiosk screen showed **AI கேட்கிறது…** ("AI is asking").
- `lk room list` showed both the kiosk and the agent in the intake room.
- Health check: `powershell -ExecutionPolicy Bypass -File scripts/check-livekit-cloud.ps1`

## Logs

| File | Service |
|---|---|
| `api.log` | backend on :4000 |
| `kiosk.log` | kiosk on :5173 |
| `admin.log` | admin on :5174 |
| `agent.log` | LiveKit Cloud voice agent |
| `face.log` | optional camera/face service on :8090 |

## Troubleshooting

| Symptom | Fix |
|---|---|
| `agent.log` has `assignment for job ... timed out` | The worker process could not start a job in time, usually because the machine was busy (large file scans, antivirus, another build). Close the heavy task and restart the agent: `scripts\restart-agent.cmd`. |
| Kiosk stays on **இணைக்கிறது…** / "Connecting…" | Check `agent.log` for a job request. If the worker is not registered, restart the agent. |
| Agent joins but there is no speech | LiveKit Cloud inference credits are exhausted or the model name is wrong. See the model list above and check Project → Usage in LiveKit Cloud. |
| `PinoCloudExporter Failed to flush logs: fetch failed` | Harmless telemetry upload failure; the interview is not affected. |
| `event loop blocked` / `VAD inference is slower than realtime` | The laptop is overloaded. Close other CPU-heavy apps; the warnings are not fatal but delay turns. |

## Notes

- This version **needs internet** at interview time (LiveKit Cloud + inference gateway).
  The fully offline version lives in `F:\ai job proctor` and is unchanged.
- `.env` contains live credentials. Never commit it, paste it into a chat, or share the
  folder. If the API secret was ever exposed, rotate it in the LiveKit Cloud dashboard.
- `apps/voice-agent/livekit.toml` still carries the old `testing-zqwc77sj` subdomain. The
  worker does **not** read it at runtime (it uses `LIVEKIT_URL` from `.env`), but update it
  before using `lk agent deploy`.
- The old cloud version was the one that could hear a candidate without headphones because
  Speechmatics + Cartesia do the heavy lifting in the cloud; the local laptop mic quality
  still matters, but the cloud models are far more forgiving than the offline Whisper setup.
