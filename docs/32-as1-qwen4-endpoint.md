# 32. The Qwen4 endpoint on AI Server 1 (on demand, takes the GPUs, gives them back)

Set up 2026-12-08 (user request). One persistent address for anything that wants the local Qwen4 model. Nothing has to
be started by hand: the first request loads the model, whatever was using the GPUs is stopped for the time being, and
10 minutes after the last byte the model unloads and everything that was stopped starts again.

| | |
|---|---|
| Endpoint | `http://100.70.25.10:8080` (AI Server 1, Tailscale only). Started at boot (`strata-proxy.service`, enabled, `Restart=always`) |
| Model | Qwen4-35B Q8_0 through Strata (`~/.config/strata/backend` = `strata-q8`; engine strata-q4-lite 0.1.77, Control 0.1.78), 1M context, images in (see Pictures) |
| OpenAI API | `POST /v1/chat/completions`, `GET /v1/models` |
| Anthropic API | `POST /v1/messages` (Claude Code, the Anthropic SDKs) |
| Health | `GET /health` (also `/api/health`): never wakes the model. Down: `{"status":"ok","loaded":false,"ondemand":true,...}` |
| Key | every API call needs it. `vault get "Strata: AS1 Qwen4 API key"` (CLI: `vault restore "Strata: AS1 Qwen4 API key" <file>`, mode 600); on AS1 it is `~/.config/strata/api_keys`. Header `x-api-key: KEY` or `Authorization: Bearer KEY` |

```
curl -s http://100.70.25.10:8080/v1/messages -H "x-api-key: $(cat ~/.claude/qwen4.key)" -H 'anthropic-version: 2023-06-01' \
     -H 'content-type: application/json' -d '{"model":"qwen4","max_tokens":200,"messages":[{"role":"user","content":"hi"}]}'
```

## What happens, step by step

1. **A request arrives and the model is down.** `strata-proxy` holds the connection (no client timeout needed on the
   proxy; set your client to wait 2+ minutes for the first call) and runs `gpu-preempt preempt --any` on both RTX 3090s.
2. **Whatever holds the cards is stopped, after its restart recipe is saved** (`~/.local/state/gpu-preempt/preempted.json`,
   mode 600; the log is `~/.local/state/gpu-preempt/log`, secrets are never logged):

   | kind | what it is | stop | when the model unloads |
   |---|---|---|---|
   | registered | a job registered with `gpu-preempt register/run` (gen2r*-e2, war-plan-*, gr3-as1, ...) | `systemctl --user stop` | restarted with its registered launcher |
   | unit | any other user/system unit with a unit file | `systemctl stop` | `systemctl start` |
   | transient | a `systemd-run` unit | its argv, env, working directory, memory limits are captured, then stop | re-created with `systemd-run --unit SAME ...` (same name, same user) |
   | clashjob | `clashjob-<id>` | `clashjobs requeue ID --why preempted-by-Strata` | nothing to do: the runner starts it again (a GPU job waits for the lease Strata holds; a job without a lease starts at once) |
   | process | a holder in no unit (shell, `nohup`) | command line, cwd, environ, stdout file captured; SIGTERM, SIGKILL after 30 s | `systemd-run --user --unit gpu-resumed-<name>-<pid>` with the same cwd/env, stdout appended; a process with a terminal is stopped but not relaunched |

   Never touched (the request answers **503** and says why): Strata itself, the display (Xorg/gdm), system services
   (sshd, tailscaled, nvidia-persistenced, ...), processes of another user, anything using <= 2 GB of VRAM, and units you
   protect (below).
3. **The model loads** (20-65 s; 49 s and 64 s measured 12-08 after the cards were preempted) and the request is answered. The very first
   call after an idle period therefore takes about 50-70 s.
4. **While it is loaded** it holds the GPU leases (`gpurun.sh`), so anything that restarts waits for the unload.
5. **10 idle minutes** (`STRATA_IDLE_MIN=10`; no open connection and no byte): `strata.service` stops, and within 10 s
   `gpu-preempt resume` restarts everything from step 2 (3 tries each). Rows/marks of the stopped jobs are on disk, so
   they continue where they stopped (only work in flight is repeated).

A stream that is still running is an open connection and is never cut. A hold keeps the model loaded.

## Controls (on AI Server 1, `ssh ai-server-1`)

| | |
|---|---|
| `strata-mode status` | model state, open connections, idle clock and unload time, hold, GPU leases, `gpu-preempt status` |
| `strata-mode on [--hold 2h\|forever]` | load now (preempting) and optionally keep it loaded, no idle unload |
| `strata-mode off [--force]` | unload now (refuses while a request is open); a hold is cleared. The stopped jobs restart |
| `strata-mode hold 3h\|off` | set / clear a hold without loading or unloading |
| `gpu-preempt status` | registered, protected and preempted lists, and every card holder with its kind |
| `gpu-preempt holders --any` | JSON per holder with the kind it would get (stops nothing) |
| `gpu-preempt protect UNIT` / `unprotect UNIT` | a protected unit is never preempted, even if registered: Strata answers 503 `... UNIT is protected`. Use it for e.g. `war-plan-*` on a war battle day |
| `gpu-preempt cancel UNIT` or `cancel PID` | a stopped job stays stopped (do this when you stop one on purpose while the model is loaded); a unit you stop by hand is never restarted |
| `gpu-preempt resume [--force]` | run the resume now (`--force` while the model is loaded) |
| logs | `journalctl -u strata-proxy -f` (request lines, preempt/start/idle/stop), `~/.local/state/gpu-preempt/log`, `journalctl -u strata` |

War-plan note: `PREEMPT=0` in a `war-plan-*` unit does not make it immune. It only means the plan does not stop other
jobs itself and waits for a free card; the unit is still registered and is preempted like the others.

## Pictures (since 2026-12-08 23:15 CST)

Both APIs take images: Anthropic `{"type":"image","source":{"type":"base64","media_type":"image/png","data":...}}` and
OpenAI `{"type":"image_url","image_url":{"url":"data:image/png;base64,..."}}`. Strata's `/health` says
`"images": true`. The picture reader (strata-vision + `~/qwen4/strata/q8unc/mmproj-BF16.gguf`) runs inside the engine;
text speed did not drop (decode 179 t/s, it was 141 before the update because the old engine also lacked the MTP draft layer).

Until 12-08 the endpoint answered 400 `this engine was started without --vision`: engine 0.1.74 had no picture reading and
Control dropped the flag. Strata 0.1.75+ reads pictures on NVIDIA; `strata update` installed 0.1.77. After any future
`strata update`, repoint `cwd` and the vision `exe` in `~/qwen4/strata/strata-q8*.json` to the new Control/engine folders
(details: ClashEngineering `ops/llm/qwen4/README.md`, section 2026-12-08). `strata update` refuses while Strata serves:
stop the proxy (`sudo systemctl stop strata-proxy`), `gpu-preempt preempt --any --by strata-update`, update, start the proxy.

Checked 12-08: a test PNG (red square, yellow disc, blue square) was described correctly via both APIs (0.5-1 s), and
`claude -p --model qwen4` on the Mac read a 1920x1080 PNG with its Read tool. An image sent while a text answer streams waits
its turn (1 request slot) and is answered.

## Claude Code on the endpoint

`claude-qwen` (taiwong2/claude-config, `windows/home/.local/bin/claude-qwen.cmd`; the Mac gets the same router):
a local router (`claude_router.py`, 127.0.0.1:18080) sends model `qwen4` to the endpoint (Anthropic `/v1/messages`) and
every other model to Anthropic with the normal login. Start `claude-qwen`, then `/model qwen4` and `/model opus` switch
any time. The key is fetched once from the vault into `~/.claude/qwen4.key`. `API_TIMEOUT_MS=900000` covers the load.
Qwen is slower than Claude and every call keeps the GPUs away from the batch jobs until 10 idle minutes pass.

## The persistent part

- `strata-proxy.service` (system unit, `WantedBy=multi-user.target`, `Restart=always`): `STRATA_IDLE_MIN=10`,
  `STRATA_PREEMPT_ANY=1`, `KillMode=mixed`, `TimeoutStopSec=960`.
- A restart (`systemctl restart strata-proxy`, a deploy) **drains**: the listener closes, open requests finish (up to 900 s),
  then it exits. `strata.service` is a different unit and keeps running; the new proxy takes the old idle clock from
  `~/.local/state/strata-ondemand/status.json`. `strata/install.sh` therefore waits until no request is open before it
  restarts the proxy (`NO_RESTART=1` skips the restart).
- `GET /health` is answered by the proxy while the model is down and never starts anything.
- Not enabled at boot: `strata.service` itself (the proxy starts it).

## Install, update, roll back

Source: ClashEngineering `ops/aiserver/as1-linux/` (`gpu_preempt.py`, `strata/`; tests `tests/test_gpu_preempt.py`,
`tests/test_strata_proxy_drain.py`), runbook section "Strata on demand" in `ops/aiserver/as1-linux/LINUX.md`.
Update: fast-forward `~/ClashEngineering` on AS1 to `origin/main` (`git push ai-server-1 origin/main:refs/heads/mirror-main`
from a checkout, then `git merge --ff-only mirror-main` there), then `bash ~/ClashEngineering/ops/aiserver/as1-linux/strata/install.sh`
(installs `gpu-preempt`, `strata_proxy.py`, `strata-mode` to `~/.local/bin`, the two units and the polkit rule
`50-strata-ondemand.rules`, which also lets poopl start/stop non-core system units for `--any`).

Roll back: (1) while the model is down run `gpu-preempt resume --force` so no transient/process entries are left (the old
tool cannot restart them); (2) reinstall the previous commit's `gpu_preempt.py`, `strata_proxy.py`, `strata-mode`, unit files
and polkit rule (`git show <prev>:ops/aiserver/as1-linux/... > file; sudo install ...; sudo systemctl daemon-reload`);
(3) restart `strata-proxy` when no request is open. The old units and rule are also in `~/qwen4-endpoint-rollback/` and the
old scripts are `~/.local/bin/{gpu-preempt,strata_proxy.py,strata-mode}.bak`. The old unit came back with `STRATA_IDLE_MIN=30`.

## Limits and gotchas

- A client that holds an HTTP keep-alive connection open pins the model loaded (an open connection is activity). Claude Code
  (checked 12-08: unloaded 10.1 min after its last call) and curl close theirs; if the model never unloads, `strata-mode status` shows who (`connections`).
- A job that is not resumable (no rows/marks on disk) loses its in-flight work when preempted: protect it
  (`gpu-preempt protect UNIT`) or do not leave it on the GPUs.
- Starting a clashjob that takes no gpurun lease while the model is loading can put it back on a card before the model
  loads; the proxy then preempts once more and otherwise answers 503 (retry).
- RAM (89 GB, ~30 GB free) is too small to freeze a GPU job into memory, so "pause" means stop + automatic restart.
- AS2 runs the same proxy as `qwen4-proxy` (its own unit); this page's behaviour (any-holder preempt, drain) is AS1 only.

## Verified 2026-12-08 (CST)

Live on AS1: 18:10 one request preempted a transient unit and a bare CUDA process plus the registered `gen2r5-e2`, the cards were free in 0.1 s,
the model was ready after 49 s (HTTP 200 after 50 s); 10.0-10.1 min after the last byte it unloaded and within 11 s everything was back
(the bare process as `gpu-resumed-python-<pid>` with the same cwd/env and stdout file, the transient unit with the same ExecStart, MemoryMax and
working directory, `gen2r5-e2` rows 74 -> 94 and still counting). A `gpu-preempt protect`ed unit gave the 503 `... is protected` with nothing stopped;
`cancel` kept a unit down; `strata-mode on --hold 30m` then `off` loaded, held and released. The clashjob kind is covered by the offline test only.
