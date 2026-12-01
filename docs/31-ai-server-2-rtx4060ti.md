# AI Server 2: the RTX 4060 Ti 16 GB (installed 2026-11-28)

A Gigabyte GeForce RTX 4060 Ti 16 GB sits on AI Server 2 next to the Strix Halo iGPU. It is for CUDA inference and small
experiments that would otherwise wait for a 3090 on AI Server 1. It does **not** replace the iGPU: the Radeon 8060S
still drives the display and the Waydroid fleet (ClashLLM), and nothing here may touch that.

| | |
|---|---|
| Card | Gigabyte RTX 4060 Ti 16 GB (AD106, sm_89), PCIe `65:00.0`, internal slot through a riser, Gen4 x8 at most |
| Power | external Corsair CS550 PSU (card only); board power limit 165 W (stock, min 150 / max 176); no persistent cap needed |
| Driver | `nvidia-headless-no-dkms-595-open` + `linux-modules-nvidia-595-open-generic` + `nvidia-utils-595`, **595.99.02** (same as AI Server 1). Secure Boot stays on: the modules are Canonical-signed, nothing is built locally |
| nouveau | blacklisted in `/etc/modprobe.d/blacklist-nouveau-4060ti.conf`, initramfs updated |
| Persistence | `nvidia-persistenced` runs with persistence mode on (drop-in `/etc/systemd/system/nvidia-persistenced.service.d/persistence-mode.conf`; Ubuntu's unit ships `--no-persistence-mode`) |

## Power order (read before touching the cables)

The CS550 has no motherboard to switch it on, so its 24-pin connector carries a **jumper: green pin 16 (PS_ON) to a black
(ground) pin**. Then:

1. Switch the CS550 on **before** booting AI Server 2. A card that gets power after AS2 booted is not seen: reboot AS2.
2. Shut AI Server 2 down **before** switching the CS550 off.
3. Both are on the same power strip, so one switch cannot leave the card powered without the host.

If `nvidia-smi` says "No devices were found" check, in this order, the CS550 switch, the riser, then `lspci -s 65:00.0`.

## CUDA: its own venv, never the repo `.venv`

`~/ClashEngineering/.venv` on AS2 holds CPU torch (2.14.1+cpu) and is pinned by running evals (their CPU settings are
registered); never change it. CUDA work uses **`~/venvs/cuda`**: the same python 3.12 as `.venv`, torch **2.14.1+cu130** and
torchvision 0.29.1+cu130 (identical to AS1), plus `ops/strixhalo/requirements.txt`.
Created with `~/.local/opt/python3.12-pie/bin/python3.12 -m venv ~/venvs/cuda`, then
`pip install torch==2.14.1 torchvision==0.29.1 --index-url https://download.pytorch.org/whl/cu130` and the requirements.
The torch wheel has sm_86 cubins, not sm_89: they run on the Ada card (verified, matmul 12.6 TFLOPS fp32, 22.6 TF32). ClashEngineering's
`backend.setup_device` used to refuse it ("needs a build with sm_89"); fixed on main (a same-major, lower-minor cubin is accepted).

## Leasing: `gpurun.sh` (one card, flock)

`ops/strixhalo/gpurun.sh` (ClashEngineering) wraps AS1's `gpurun.sh`: the card is leased by holding an flock on
`/dev/shm/as2-gpu/gpu0.lock` for the life of the command, so two jobs never share it; it vanishes when the command dies. It
also sets `CUDA_DEVICE_ORDER=PCI_BUS_ID` and `CUDA_VISIBLE_DEVICES=0` (the iGPU is not an NVIDIA device, so it is never in scope).

```
ops/strixhalo/gpurun.sh --status
ops/strixhalo/gpurun.sh --wait-min 60 -- ~/venvs/cuda/bin/python -m clashlab.xxx      # exit 3 if the card stays busy
clashjobs submit --lane gpu-as2 --cpus 8 --mem-gb 24 -- $HOME/ce_X/ops/strixhalo/gpurun.sh --wait-min 60 -- ...   # absolute path: cwd is ~/ClashEngineering
```

Use the clashjobs lane `gpu-as2` (one job at a time) for the queue, accounting and logs; the lease picks the card. Keep
AS2 MemAvailable >= 16 GB (12-01: floor 45 -> ~10 GB, as2gpu start 16 / stop 12) and keep CPU use small while registered evals run (they share the 32 threads).

## Measured speed (2026-11-28/29)

ca4 forward (served ckpt `rl_01020_ema.pt`, one captured served row tiled to B, `ops/strixhalo/gpu_fwd_bench.py`; AS1 3090
numbers are SPEED19 9.1, same method, same ckpt):

| B | 4060 Ti graph fp32 | 4060 Ti eager fp32 | 4060 Ti bf16 graph | AS2 CPU, 4 threads (under eval load) | 3090 graph fp32 |
|---|---|---|---|---|---|
| 1 | 4.6 ms (217 rows/s) | 6.7 ms | 8.7 ms | 19.2 ms | 4.33 ms |
| 4 | 5.4 ms (735/s) | 7.1 ms | 8.8 ms | 62 ms | 5.32 ms |
| 16 | 17.5 ms (915/s) | 15.6 ms | 9.6 ms (1666/s) | 207 ms | 10.85 ms |
| 32 | 33.8 ms (947/s) | 29.8 ms | 17.2 ms (1865/s) | not run | 18.16 ms |

Small batches are host-dispatch bound, so the card matches the 3090; from B16 on it is compute bound and the 3090 is
1.6-1.9x faster in fp32 (bf16 roughly halves the 4060 Ti's time at B16+, but it is a different numerics class: RL parity
failed in SPEED19 9.1, so only for new pre-registered reads). Against 4 CPU threads the card is 4x (B1) to 12x (B4, B16).

Served planner (STACK19: lsr8 + META19 TH18 pick, budget 15 s, 8 procs, 20 keys of the D0 set, `as2gpu_bench.sh cuda`, device class
cuda-fp32-graph): plan wall **p50 7.1 s, p95 12.0 s, max 12.2 s**, 0 errors, 3-star 16/20 and mean G 3.78, plan `line_sha` equal to the 3090
run on 19 of 20 keys. AS1's 3090 TA run (same keys): p50 9.6 s, p95 10.1 s, max 10.2 s, 3-star 16/20, G 3.78. The AS2 median
is lower because Zen 5 runs the 8 engine/planner processes faster, but its tail is wider because it shared the CPUs with two
registered evals (12 threads) while it ran. Not a speed result for gating: AS1's own run had the other 3090 training.

## Good for / not good for

Good: GPU inference server for AS2's RL actors in future rounds (R2: the actors' CPU forwards are 92 % of their time;
a B4 forward is ~12x faster than 4 CPU threads), new eval benches with `device cuda` (only as new pre-registered reads, never
by changing a registered eval), the engine tree-search gate (`docs/attacker/ENGINE_SPEED.md`) with the CPUs here while AS1
is busy, OutcomeNet / next-state experiments up to ~14 GB. Not for: PPO learner updates (3090s), anything needing more than 16 GB,
fp32 batches >= 16 when a 3090 is free. No default is flipped by this install; running and registered evals stay on CPU.

## Waydroid and the DRM render node (2026-11-28)

With the 4060 Ti present, NVIDIA is `renderD128` (vendor 0x10de) and the AMD iGPU is `renderD129` (0x1002). Waydroid's
gralloc/lxc config pointed at renderD128 and the container failed to boot. Node numbers can move again (eGPU unpowered
at boot, reboot order), so nothing may hard-code them.

- Fix: `/usr/local/sbin/waydroid-drm-fix` (repo: `ops/strixhalo/waydroid-drm/`) finds the node whose
  `/sys/class/drm/renderD*/device/vendor` is 0x1002. If `drm_device` in `/var/lib/waydroid/waydroid.cfg` or
  `gralloc.gbm.device` in `waydroid_base.prop` differs, it rewrites the cfg and runs `waydroid upgrade --offline`.
  Idempotent; logs to the journal (`journalctl -t waydroid-drm-fix`). `--dry-run` only reports.
- Hooks: `waydroid-drm-fix.service` (root oneshot, `Before=waydroid-container.service`, wanted by it) at boot, plus a
  drop-in `waydroid-container.service.d/drm-fix.conf` (`ExecStartPre=-`) so a plain container restart is covered too.
- Tested 22:32 CST: cfg forced to renderD128, container restarted -> cfg, base prop and lxc config_nodes all back to
  renderD129; Android booted, adb up, fleet restarted.
- wd2 (second instance, replay collector, paused): `wd2.py` now resolves the AMD node at start
  (`amd_render_node()`); the existing generated `/var/lib/waydroid2/lxc/waydroid2/config_nodes` and `waydroid.prop`
  were sed-patched to renderD129. Not started.
- Backup of the cfg: `waydroid.cfg.bak-4060ti` (lead) and `waydroid.cfg.bak-drmfix`.

## Strata on the 4060 Ti: Qwen3.8-Flash-Next (measured 2026-11-29 19:55-20:30 CST)

Orca Qwen3.8-Flash-Next-Uncensored IQ3_XXS (the model AS1 serves, 85 GB GGUF in two shards, 49.8 GiB expert arena) through
Strata 0.1.65 CUDA 13 on the 4060 Ti. Test tree `~/strata-test/` on AS2 (docs/24 "Strata on AS2's RTX 4060 Ti"). Nothing installed
system-wide; server stopped afterwards (VRAM 2 MiB, MemAvailable back to 80 GB). Needs the full pack copy: `orca/packs/orca-iq3_xxs/`
with `dense.bin` (1,485,606,400 bytes, md5 d8c11586...; a first copy was truncated at 1.31 GB and the engine failed with
`blk.42.hc_ffn_inject.weight: short read`), `tokenizer/`, `index.txt`, `native_experts.txt`, `compat-bf16.json`, `conversions.json`.

Launch (config `~/strata-test/strata-orca-4060.json`, engine args `--pack ... --native <shard1> --ple-gguf <shard1> --expert-profile
~/strata-test/src/terminal/data/expert-profile.bin --expert-cache auto --prefill 512 --resident-budget-gib 8 --max-context 32768 --kv int8
--spec 4 --spec-min-p 0.5`, no `--mtp`; a native IQ pack refuses to start without `--spec T>=2`):

```
cd ~/strata-test/src; export XDG_DATA_HOME=~/strata-test/xdg STRATA_API_KEY=<key>
~/ClashEngineering/ops/strixhalo/gpurun.sh --wait-min 0 -- ~/strata-test/venv/bin/python terminal/serve/server.py \
  --engine strata --config ~/strata-test/strata-orca-4060.json --host 127.0.0.1 --port 8098
```
Stop: SIGTERM the `server.py --engine strata` pid (lease and VRAM are released). Bench: `K=<key> venv/bin/python sbench.py 8098 orca-flash-next-iq3`.

| | `--resident-budget-gib 8` | `--resident-budget-gib 16` |
|---|---|---|
| health ok / ready for requests | ~20 s / ~60 s (window warm-up) | ~25 s / ~60 s |
| VRAM | 15.4 GB (expert cache 5,491 slots = 11.1 GiB) | 15.5 GB |
| MemAvailable (80 GB idle) | min 58.4 GB | min 48.8 GB |
| 50 tok prompt | TTFT 4.1 s, decode 14.5 tok/s | TTFT 3.1 s, decode 16.1 |
| 2,178 tok | TTFT 20.9 s (prefill 104 tok/s), decode 17.5 | 16.4 s (133), decode 26.4 |
| 8,646 tok | 55.6 s (156 tok/s), decode 24.7 | 46.4 s (186), decode 29.1 |
| 25,880 tok | 149.7 s (173 tok/s), decode 27.5 | 129.5 s (200), decode 28.7 |

Decode rises with each request (the hot experts move into the card/RAM tier; the first request is coldest, and the 16 GiB run
started warm in the OS page cache). Prefill is PCIe bound (probe 6.7 GB/s, link Gen4 x4-x8): 100-200 tok/s.

Comparison: AS1 2x3090 Strata (same model, MTP on): decode ~148 tok/s, prefill ~1,440 tok/s at 23k, load 22 s. AS2 iGPU halogen
(Flash-Next): decode ~43 tok/s idle, 24-33 under battle load, prefill ~1,500 at long context. The 4060 Ti is 5x slower than AS1 at
decode, 7-14x slower at prefill, and slower than the iGPU at every length (decode 0.4-0.65x of iGPU idle, prefill ~0.1x), while using the whole card, 8-16 GiB pinned/
resident RAM plus a 50 GB page-cache working set on AS2's SSD. Qwen3.6-35B-A3B on the same card (docs/24) is much faster
(64 tok/s) but is a different, smaller model.

Recommendation: do not use the 4060 Ti for Flash-Next. The iGPU path is faster, needs no extra RAM pressure, and AS1 is far faster for
long contexts. Keep the card for the CUDA RL/planner work above; if a small second LLM lane is ever wanted on it, use
Qwen3.6-35B-A3B (64 tok/s short ctx). The test tree can be deleted (orca models 85 GB) when no longer needed.

## Standing filler: the `as2gpu` orchestrator (2026-11-29)

User 11-29 23:00: the card sat idle. `ops/strixhalo/as2gpu.py` (unit `as2gpu`, systemd --user, 20 s loop, stdlib only) keeps it busy with
PRE-REGISTERED, stoppable work. Priority: (0) EXTERNAL: any `gpurun.sh` process that is not ours, any clashjobs job on lane `gpu-as2`
(running or queued), or a foreign compute process makes it SIGTERM its own job (wmnet saves `last.pt`) and start nothing until the card
has been quiet for 120 s. The registered wide-search Q-A run (WIDE_SEARCH.md WS-1, lane gpu-as2 + gpurun) therefore always wins.
(1) `wm_shake`: WORLD_MODEL.md s12 pipeline shake-out on the real shards (500 steps; descriptive, not a gate read, not the registered
checkpoint). (2) `wm_dev`: s6 development fit, starts only when the generator has written >= 10 M samples (`wm/gen2` w*_r*.json);
2 epochs over a frozen symlink snapshot, val = every 33rd shard; dev only, the registered checkpoint is the 20 M fit.
Guards (12-01, was 45/42): MemAvailable >= 16 GB to start, job stopped below 12 GB for 30 s (MEM_START/MEM_STOP in as2gpu.py, f262844c; the running as2gpu.service process keeps 45/42 until its next restart), temp <= 80 C to start / 85 stop.
Outputs and log: `~/ClashRuns/as2gpu/{log.md,wm_shake,wm_dev}`. Not offloaded: registered gate benches (R1/R2 latency/served reads keep
their device class; R2 forbids the card for actors).
Status: `python3 ~/ClashEngineering/ops/strixhalo/as2gpu.py plan`. Stop: `systemctl --user stop as2gpu` (the job is left running) or
`touch ~/ClashRuns/as2gpu/STOP` (stops its job cleanly and exits). Undo: `systemctl --user disable --now as2gpu; rm ~/.config/systemd/user/as2gpu.service`.
Install: `cp ~/ClashEngineering/ops/strixhalo/as2gpu.service ~/.config/systemd/user/ && systemctl --user daemon-reload && systemctl --user enable --now as2gpu`.

See also: AS1 serves Flash-Next again since 2026-12-01 (unit `as1-llm`, auto-yield to gen2 work): docs/24 "2026-12-01 update".
