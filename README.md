# AI Server Handbook

How to use Tai's AI server — written for **agents**, not just people.

If you are an agent that has just been pointed at this machine: read
[`AGENTS.md`](AGENTS.md) first. It is short, and it is the part that stops you
breaking something.

---

## What this machine is

A workstation-class box that does GPU work on demand and **sleeps when nobody
needs it**. Two RTX 3090s, 96 GB RAM, a 16-core Ryzen. It runs local LLM
inference, image generation and upscaling, model fine-tuning, and headless
Claude Code sessions.

The three things that make it different from a laptop you SSH into:

1. **It may be asleep.** It suspends to S3 when its queue is empty. You wake it
   by queueing work — see [Waking it](docs/05-wake-and-power.md).
2. **The GPUs are shared.** Never pick a card yourself. Take a lease. Two jobs
   that both "picked the freest GPU" once landed on the same card while the
   other idled — see [GPU leasing](docs/03-gpu-leasing.md).
3. **Long work belongs in the queue, not in your session.** A queued job
   survives your session ending, the box sleeping, and the machine rebooting.

**Clash of Clans system (since 2026-10-10):** this machine does only its **GPU
training**. All Clash CPU work and the ClashLab website (http://ai-server-2:8787)
live on **AI Server 2** — see [AI Server 2](docs/15-ai-server-2-battle-box.md). Since 2026-10-13 AI Server 2 also trains
attacker arms on its iGPU when the 3090s are taken (LLM mode still takes precedence).

---

## Start here

| I want to… | Read |
|---|---|
| Understand the machine before touching it | [Orientation](docs/01-orientation.md) |
| Run something (now, later, or while it sleeps) | [The job queue](docs/02-job-queue.md) |
| Use a GPU without fighting other jobs | [GPU leasing](docs/03-gpu-leasing.md) |
| Upscale or fix an image | [Imaging](docs/04-imaging.md) |
| Wake it, or understand when it sleeps | [Wake and power](docs/05-wake-and-power.md) |
| Reach it from another machine | [Remote access](docs/06-remote-access.md) |
| Not repeat an expensive mistake | [Best practices](docs/07-best-practices.md) |
| Fix something that is broken | [Troubleshooting](docs/08-troubleshooting.md) |
| Chat with it (Discord), run the local model as an agent | [Agents and chat](docs/09-agents-and-chat.md) |
| Work on the box as a developer (Antoine), or manage developer access | [Developers](docs/12-developers.md) |
| Install the DeepSeek Harness (`dsh`) on another device (Mac, Linux, Windows) | [dsh install guide](docs/21-dsh-install.md) |
| Keep agent work going through Claude usage limits (queue, auto-resume after reset, dsh fallback, `aq note`) | [Agent queue](docs/22-agent-queue.md) |
| Find, check or restore an archived Clash model (attacker / designer / BaseFinder checkpoints in Google Drive) | [Model archive](docs/23-model-archive.md) |
| Use an LLM from AI Server 1 (it serves none since 2026-10-12: the relay to AI Server 2, Antoine's :1234, the override) | [AS1 serves no LLM](docs/24-as1-no-llm.md) |
| See that the watchdogs (keepers) are alive, and what still needs an agent during a Claude outage | [Keepers heartbeat](docs/25-keepers-heartbeat.md) |
| Queue training / eval jobs that start by themselves when a GPU or CPU frees up (no agent needed) | [Training backlog](docs/26-training-backlog.md) |
| Make sure every GPU is training and the main run never stops (finished / stuck -> resume, idle GPU -> next job) | [Train guard](docs/27-train-guard.md) |
| Run the official Clash client headless on AI Server 2 (Waydroid) for coaching / remote play; start, stop, remove | [Waydroid on AS2](docs/28-waydroid-as2.md) |
| Get a password/token for an agent from the user's Bitwarden vault (headless `bw` on AI Server 1); add a new credential | [Bitwarden vault](docs/29-bitwarden.md) |
| Drive coding agents from the iPhone (Paseo app), let the local OpenCode/Strata agent start and talk to other agents; start/stop/update/pair | [Paseo on AS1](docs/30-paseo-as1.md) |
| Use the local Qwen4 model from anywhere (persistent endpoint on AI Server 1: loads on a request, preempts any GPU job, unloads after 10 idle min and restarts them; `strata-mode`, `gpu-preempt`, Claude Code `claude-qwen`) | [AS1 Qwen4 endpoint](docs/32-as1-qwen4-endpoint.md) |
| What `dsh` does (AI Server 2 default backend, LLM mode, idle unload), routing, troubleshooting | [DeepSeek Harness setup](docs/10-dsh-setup.md) |
| Write a story, poem or lyrics with Gemma 4 | [Creative writing](docs/11-creative-writing.md) |
| Use the Flash-Next LLM on AI Server 2 (Strix Halo, gufo; the dsh default), or turn it on/off (`llm-mode`) | [AI Server 2 (Strix Halo) LLM](docs/17-ai-server-2-llm.md) |
| Use AI Server 2 (the Clash battle box: engine, league battle workers) | [AI Server 2 battle box](docs/15-ai-server-2-battle-box.md) |
| Use the RTX 4060 Ti 16 GB on AI Server 2 (power order, driver, CUDA venv, GPU lease, measured speed, what it is good for) | [AS2 RTX 4060 Ti](docs/31-ai-server-2-rtx4060ti.md) |
| Wake AI Server 2, see why it is (not) asleep, keep it awake | [AI Server 2 wake and power](docs/16-ai-server-2-wake-and-power.md) |
| Train designer / BaseFinder models on Colab so the 3090s stay on the attacker | [Colab burst GPU](docs/18-colab-burst-gpu.md) |
| Run / stop the attacker's battle simulation (WSL2 distro clash-sim) | [clash-sim WSL](docs/19-clash-sim-wsl.md) |
| TPC (the user's PC) as a capped CA-4 actor / GPU host | [TPC fleet host](docs/20-tpc-fleet-host.md) |

Agent skills live in [`skills/`](skills/) — drop them into a project's
`.claude/skills/` (or your harness's equivalent) and an agent gains these
capabilities with the guardrails attached.

---

## The 60-second version

```bash
ssh poopl@192.168.1.24          # LAN
ssh poopl@100.71.113.77         # anywhere, via Tailscale

Q="C:/AI-Server/scripts/jobqueue.py"

python $Q status                                  # is it busy? why is it awake?
python $Q submit --kind image --arg Src="C:\pics\a.jpg"
python $Q submit --kind claude --arg Prompt="..." --at 03:00
python $Q list                                    # queue + recent results
```

If the box does not answer, it is asleep. Wake it:
[Waking it](docs/05-wake-and-power.md) — from the LAN it takes seconds.

---

## What is where

| | |
|---|---|
| Machine scripts | `C:\AI-Server\scripts\` |
| Runtime state (queue, leases, config) | `C:\AI-Server\state\` |
| Logs | `C:\AI-Server\logs\` |
| Models | `C:\AI-Server\models\` |
| Imaging pipeline (versioned) | `korean-Pharmacy-Workspace/tools/imaging/` |

`C:\AI-Server` is **not** a git repository. The scripts are mirrored into
`korean-Pharmacy-Workspace/ops/ai-server-scripts/` for history. Edit the live
copies; keep the mirror in sync.

---

## Status of this handbook

Written 2026-08-25 against the machine as it actually is, with every claim
checked on the box rather than assumed. Where something is **unverified**, it
says so — see the "Not yet proven" notes. Do not quietly upgrade an unverified
claim to a verified one; re-test it and update the file.
