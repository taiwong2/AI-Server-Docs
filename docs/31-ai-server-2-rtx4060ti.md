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
AS2 MemAvailable >= 45 GB and keep CPU use small while registered evals run (they share the 32 threads).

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
