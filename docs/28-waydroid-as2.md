# 28. Waydroid on AI Server 2 (live Clash client for coaching)

Set up 2026-11-11/12 (CST). Purpose: run the official Clash of Clans client headless on AI Server 2 so a coaching /
upgrade-suggestion tool can take screenshots and send taps, and so the user can play on it remotely.

## Result

- The official client **18.647.5** (Supercell signing cert SHA-256 `9ea146d9…`, same as the Play build) runs under
  Waydroid on AS2 with **no anti-tamper (Quago) error**: through first launch, the age gate, the full tutorial
  (including the tutorial attack) and a relaunch.
- Waydroid used its **stock device identity** (`WayDroid x86_64 Device`, userdebug/test-keys). No build props were
  changed, nothing was patched, no root hiding.
- Why it works where redroid / AVDs / Cuttlefish failed on AS2 (protector codes 02/16): best explanation is that
  18.647.5 ships **x86_64 native libraries**, so no ARM translation (libndk/houdini) is involved. The old 18.647.2 APK
  only showed "Update is available!" (needs Play Store), so 18.647.5 was taken from APKMirror.
- Account created on it: **Grimwick47** (TH2, tutorial done, age 21, no Supercell ID / email linked, nothing bought).
  It exists only on this install until the user links it to their Supercell ID (Settings → Supercell ID).
  Supercell ID also gives in-game account switching between the user's accounts.

## Layout on AS2

| What | Where |
|---|---|
| Control script | `~/waydroid-coach/wd.sh start\|stop\|status\|shot OUT.png` |
| RAM guard | `~/waydroid-coach/ramguard.sh` (user unit `wd-ramguard`): stops the session when MemAvailable < 25 GB, to protect research jobs |
| User units (not enabled at boot) | `~/.config/systemd/user/wd-weston.service` (headless weston), `wd-session.service`, `wd-ramguard.service` |
| APKs | `~/waydroid-coach/coc_18.647.5.apk`, `com.supercell.clashofclans_18.647.2.apk` (outdated) |
| Images / data | `/var/lib/waydroid` (LineageOS 20 GAPPS), `~/.local/share/waydroid` (Android data, incl. the account) |
| Container limits | appended to `/var/lib/waydroid/lxc/waydroid/config`: 4 cores, 6 GB RAM, no swap (original: `~/waydroid-coach/lxc_config.orig`) |
| Kernel module | `binder_linux`, loaded at boot via `/etc/modules-load.d/waydroid-binder.conf` |
| Install record | `~/waydroid-coach/dpkg_before.txt` / `dpkg_after.txt`, `getprop_stock.txt`, `shots/` |
| Screenshots on Mac | `~/Documents/ClashRuns/waydroid-coach/` (`v5stock_t60_agegate.png`, `new_account_done.png`, …) |

Packages: waydroid 1.6.3 (repo `/etc/apt/sources.list.d/waydroid.list`, key `/usr/share/keyrings/waydroid.gpg`),
weston, lxc + deps. `waydroid-container.service` (system) is installed by the package. `pipewire-pulse.socket` must be
running (Waydroid will not start without an audio socket); `wd.sh start` covers the rest.

## Use

```
# on AS2
~/waydroid-coach/wd.sh start      # weston + session + guard, unfreezes, launches Clash
~/waydroid-coach/wd.sh status
~/waydroid-coach/wd.sh shot out.png
~/waydroid-coach/wd.sh stop
adb -s 192.168.240.112:5555 ...   # container adb (AS2 key authorised)

# from the Mac (adb key authorised)
ssh -f -N -L 15555:192.168.240.112:5555 ai-server-2
~/Library/Android/sdk/platform-tools/adb connect localhost:15555
scrcpy -s localhost:15555         # brew install scrcpy; view + play
```

Screen is 1600x900 landscape. If the screen stops updating the container is frozen: `wd.sh start` unfreezes it. If the
game vanished, the RAM guard probably stopped the session (research jobs use most of AS2's RAM): `wd.sh start` again.
Resource use at idle: ~0.3 core, ~1.1 GB app RAM (4.7 GB with cache, peak 5.7 GB), weston ~90 MB; disk ~3 GB images +
1.7 GB data.

## Status

Stopped 2026-11-12 (CST) at the user's request (`wd.sh stop`, `waydroid session stop`, `waydroid-container` stopped).
Everything stays installed; `wd.sh start` brings it back with the account intact.

## Remove completely

```
~/waydroid-coach/wd.sh stop; sudo waydroid session stop; sudo systemctl disable --now waydroid-container
sudo apt purge waydroid weston lxc   # plus the deps in diff dpkg_before.txt dpkg_after.txt
sudo rm /etc/apt/sources.list.d/waydroid.list /usr/share/keyrings/waydroid.gpg /etc/modules-load.d/waydroid-binder.conf
sudo rm -rf /var/lib/waydroid; rm -rf ~/.local/share/waydroid ~/waydroid-coach
rm ~/.config/systemd/user/wd-{weston,session,ramguard}.service
```
Removing `~/.local/share/waydroid` deletes Grimwick47 unless it was linked to a Supercell ID first.

## Rules

Research jobs on AS2 have priority: keep the cgroup caps and the RAM guard. Do not patch the game or hook its
protector. Never log into accounts on the user's behalf; the user signs in / links Supercell ID.

## LLM player (from 2026-11-12 14:00 CST)

The user gave Grimwick47 to an LLM to play everything except battles (upgrades, building, layouts, clan/war management).
- Control CLI on AS2: `~/waydroid-coach/coc up|busy|shot|tap|hold|swipe|drag|text|back|home|zoomout`.
- Player: aq task `coc-player` (Sonnet, every 2 h, <= ~25 min per session), prompt
  `~/.claude/agent-queue/prompts/coc/player.md`; memory = `~/waydroid-coach/llm-player/journal.md` (+ `shots/`).
- It never acts while the user is connected with scrcpy, or while `~/waydroid-coach/llm-player/PAUSE` exists
  (`touch` to pause, `rm` to resume). It stops Waydroid after each session to give RAM back to research, and does not
  start when host MemAvailable < 30 GB.
- Stop for good: `aq cancel <coc-player id>`.

## ClashLLM (from 2026-11-12 evening; replaces the Sonnet pixel player)

ClashLLM (`clashllm/` in ClashEngineering) lets a small model (Claude Haiku via the Anthropic API by default) play
Grimwick47: compact JSON state + numbered menu in, one-line reply out, every action executed and verified by code.
Full runbook: `clashllm/README.md` in the repo.
- Code: server worktree `~/ce_clashllm`, venv `~/clashllm-venv`, data `~/clashllm-data/accounts/grimwick47/`
  (journal, shots, schedule.txt). API key: `~/.config/clashllm/anthropic_key` (chmod 600).
- One session: `cd ~/ce_clashllm && ~/clashllm-venv/bin/python -m clashllm play --backend anthropic --max-steps 20`.
- **Switched ON 2026-11-12 evening (user's request): unattended play + multiplayer farming.** The systemd user unit
  `clashllm-daemon` is enabled (lingering on, survives logout/reboot). Each wake: PAUSE/scrcpy check -> Sonnet
  commander if its directive is > 24 h old -> `coc up` (refused below the RAM floor: retry in 20 min) -> Haiku
  session (<= 40 steps, <= 45 min: collect, build from the plan, farm when the next upgrade needs loot, train) ->
  schedule.txt/json + status.json -> Waydroid stopped (under the device lease) when the next wake is > 20 min away.
- Report: `cd ~/ce_clashllm && ~/clashllm-venv/bin/python -m clashllm report` (last 24 h: sessions, upgrades,
  attacks, stars, loot, gems spent, errors, next wake; `--hours N`, `--json`). Next wake:
  `cat ~/clashllm-data/accounts/grimwick47/schedule.txt`. Log: `journalctl --user -u clashllm-daemon -f`.
- **Pause** (daemon keeps running, touches nothing): `touch ~/clashllm-data/PAUSE`; resume: `rm ~/clashllm-data/PAUSE`.
  The old `~/waydroid-coach/llm-player/PAUSE` also works; scrcpy attached = hands off (retry in 10 min).
- **Stop**: `systemctl --user stop clashllm-daemon`; keep it off after reboot: `systemctl --user disable --now
  clashllm-daemon`; on again: `systemctl --user enable --now clashllm-daemon`. Waydroid: `~/waydroid-coach/wd.sh stop`.
- Attack switch `~/clashllm-data/ATTACK` (or `$CLASHLLM_ATTACK`): `off` | `single` (goblin maps) | `multi`
  (multiplayer farming; set 11-12). Anything else is off. `echo off > ~/clashllm-data/ATTACK` stops attacks only.
- One driver at a time through the device lease (`coc lease STATUS`); hold it (`coc lease ACQ me`) to do manual work.

## 2026-11-13 thrash hang and the memory guard

**What happened (05:15-11:06 CST, power cycle at 11:09).** LLM mode went on at 03:19; gufo loaded at 03:25 with
`gpu_device_used_mib=100065` (97.7 GiB GTT; docs/17 measured 90.8 GiB with a smaller cache) and the 2-session prompt
cache added ~6 GiB of GTT snapshots under heavy dsh use (123k-token prompts until 05:13). The kernel OOM reports show
`gpu_active` 106-107 GiB. Waydroid + ClashLLM were started beside it at 05:01 (daemon; the floor then still used plain
MemAvailable) and 05:13 (manual). Global OOMs at 05:02 (clashllm-daemon), 05:27, 05:52, 07:09 and 10:40 picked small
processes (Waydroid apps, baseimg) while the 8 GB swap file was full and kswapd thrashed; sshd could not finish a
banner for hours. Userspace anon at the 05:27 OOM was only 3.4 GB. The GPU memory is not killable (gufo -900).

**CMA blocks: solved 2026-11-13 12:49 CST (`kho=off`).** The ~13.2 GiB of migratetype-CMA pageblocks (counted in
MemAvailable, unusable by GTT/kernel allocations; `CmaTotal 0`, `/sys/kernel/mm/cma` empty) were the **Kexec HandOver
(KHO) scratch areas**: Ubuntu's 7.0 kernel has `CONFIG_KEXEC_HANDOVER_ENABLE_DEFAULT=y`, and KHO marks its scratch
memory MIGRATE_CMA. `/sys/kernel/debug/kho/out/scratch_len` listed 0x2f800000 + 0x210a00000 + 0x10be00000 = 13.2 GiB.
Fix: `kho=off` appended to `GRUB_CMDLINE_LINUX_DEFAULT` (backup `/etc/default/grub.bak-kho1113`), `update-grub`,
reboot. After it: `CmaFree 0`, MemAvailable 118.8 GB idle. KHO is only for live-update kexec, unused here. The
`usable = MemAvailable - CmaFree` formula in the floors/guards stays correct (CmaFree is now 0).
The reboot killed the 6 p100exit lanes (exit -15, marked failed, no auto-requeue); they were resubmitted with the same
env (resumable script) as 09148ba53f17 b13e33bcd9c8 1ee696cf8903 441fca705782 6fb8013340d7 35345ed98c29.

**Budget with LLM mode on (measured 11-13, before `kho=off`).** MemTotal 121.2 GiB - CMA 13.2 = ~108 GiB usable. gufo 97.7 at load +
up to ~6 GiB cache = ~103.5; kernel/services ~2. Left: **~2-3 GiB**. Waydroid (~3 GB RSS + GPU buffers) + ClashLLM
lean (~3.3 GB peak) need ~6-7 GB plus margin, so they do **not** fit beside the model once the prompt cache has filled.
The `coc up` floor (9 GB usable in LLM mode) refuses correctly (it did at 05:12). Options, the user's call: free the
CMA blocks (above); gufo `--cache-ram-bytes` 8 GiB -> 2 GiB (~4-5 GiB back); `--sessions 1` (halves the KV).
Without LLM mode: ~77 GiB usable with 6 p100exit lanes running.
**After `kho=off`:** ~121 GiB usable - gufo ~103.7 - ~2 = **~15 GiB left** with a full cache, enough for Waydroid +
ClashLLM (~6-7 GB) with margin; the 9 GB `coc up` floor now passes. To be confirmed live the next time LLM mode is on.

**Deployed levers (ops/strixhalo/memguard/, `sudo sh ~/ClashEngineering/ops/strixhalo/memguard/install.sh`):**
- `as2-memguard.service` (root, mlockall, every 2 s): warn at usable < 4 GB / PSI some > 40; shed `wd-session`,
  `clashllm-daemon`, `wd-weston` at usable < 2 GB, PSI full > 20, or swap almost full with usable < 4 GB; at usable < 1 GB
  or PSI full > 50 SIGKILL the biggest process with oom_score_adj >= 500 (Waydroid apps 905, ClashLLM 1000). Never
  clashjobs (200), gufo (-900), sshd (-1000), tailscaled (-950). Overrides: `/etc/ai-server-2/memguard.json`. Log:
  `journalctl -u as2-memguard`, `/var/log/as2-memguard.log`.
- `zram-as2.service`: 8G zstd zram at priority 100 ahead of the 8G swap file.
- ssh.service `MemoryMin=256M` (no OOMScoreAdjust: sshd sets itself to -1000 and hands the unit value to sessions),
  tailscaled `OOMScoreAdjust=-950 MemoryMin=256M`.
- `llm-mode` stops `clashlab-baseimg` while the model is resident (llm_lanes.json `pause_units`).
- A flag that outlives a reboot no longer sticks: the idle watcher turns LLM mode off when the model is gone
  (llm-gufo not running, no `on` in flight), and keepers starts a fresh watcher with systemd-run (its old `restart`
  of the transient unit returned 5 for an hour after the power cycle).

**Waydroid after the 11-13 reboot (fixed 12:00 CST).** `coc up` returned `NOT_STARTED adb`: `/var/lib/waydroid/waydroid.cfg`
named the binder nodes `binder`/`vndbinder`/`hwbinder`, but Waydroid allocates `anbox-*` nodes in binderfs at boot, so
LXC could not bind-mount `/dev/binder` and the 666 chmod hit a missing path. cfg now says `anbox-binder`,
`anbox-vndbinder`, `anbox-hwbinder` and `lxc/waydroid/config_nodes` mounts `/dev/anbox-*` onto `dev/{binder,...}`
(backups `~/waydroid-coach/*.bak-binder1113`). After changing either, `sudo systemctl restart waydroid-container`
(it prepares/chmods the drivers once per service start). A stale "Session RUNNING / Container STOPPED" needs
`wd.sh stop; sudo waydroid session stop` before `coc up` (wd-session stays active otherwise).

## 2026-11-16: updated to CoC 19.32.4 (13:45-13:56 CST)

- Found: Waydroid session + container **running** (not stopped), Clash 18.647.5 (versionCode 180647006) in the
  background, launcher on top; ClashLLM daemon active but PAUSEd by the user since 11-14 23:50.
- APK: APKMirror `com.supercell.clashofclans_19.32.4-190032005_minAPI24(arm64-v8a,armeabi-v7a,x86_64)(nodpi)`, a plain
  APK (not split/.apkm) with arm64-v8a, armeabi-v7a and x86_64 libs, sha256 `99b5441d…d210bb0`. On AS2:
  `~/apks/coc_19.32.4.apk`.
- Backup before install: `~/apks/backup_18.647.5/` (tar of `/data/data/com.supercell.clashofclans` from
  `~/.local/share/waydroid/data/data`, plus `dumpsys package` and `pm path`).
- Install: `adb -s 192.168.240.112:5555 install -r ~/apks/coc_19.32.4.apk` (streamed, ~13 s, in place; firstInstallTime
  stays 11-12). Result: versionName **19.32.4**, versionCode **190032005**, primaryCpuAbi **x86_64** (no native bridge),
  targetSdk 36.
- Launch: `monkey` fails (exit -5); use `am start -n com.supercell.clashofclans/com.supercell.titan.GameApp`.
  It shows the age gate, ToS notice, Usercentrics privacy dialog, then loads to a village. **No protector/Quago error.**
  Screenshots: Mac `~/Documents/ClashRuns/waydroid-coach/v19324_*.png` (`v19324_t_loaded.png` = village).
- Account: the village that loaded is a **fresh tutorial account (TH1, "Welcome Chief")**, not Grimwick47. This was
  not caused by the update: the pre-update backup already shows the app's prefs recreated at 08:36 CST today
  (`storage.xml` 402 bytes, Supercell ID plugin activity 09:22-09:28), i.e. the data had been cleared/reset before the
  update. To get Grimwick47 back: Settings -> Supercell ID (if it was linked), done by the user.
- Left: session/container running (as found), game in background, launcher on top, device lease released.

## Second instance (wd2, replay relay client; added 2026-11-22 CST)

A second, isolated Waydroid container for the ClashReplays session relay, next to the fleet's. Controller:
`ops/strixhalo/waydroid2/wd2.py` in ClashEngineering (server worktree `~/ce_replaywd`). **Off by default**; nothing of
it runs unless started. It never uses the fleet's resources:

| | fleet (untouched) | wd2 |
|---|---|---|
| LXC | `waydroid`, `/var/lib/waydroid/lxc` | `waydroid2`, `/var/lib/waydroid2/lxc` (cgroup `lxc.payload.waydroid2`) |
| binder | `anbox-*` | `/dev/binderfs/wd2-{binder,vndbinder,hwbinder}` |
| network | `waydroid0` 192.168.240.0/24 | `waydroid1` 192.168.241.0/24, own dnsmasq, iptables-legacy rules tagged `wd2` |
| weston | `wayland-wd` (wd-weston) | `wayland-wd2` (transient user unit `wd2-weston`, 512 MB / 50% CPU) |
| data | `~/.local/share/waydroid/data` | `~/.local/share/waydroid2/data` (fresh guest account, TH1 tutorial, no Supercell ID) |
| images | `/var/lib/waydroid/images` | same files, own read-only `noload` loop mounts |

Caps: cpu.max 3 cores, cpu.weight 20, memory.high 5G, memory.max 6G, no swap (peak seen 4.8 GiB with Clash loaded).
Guard: transient root unit `wd2-guard` stops wd2 when MemAvailable < 28.5 GB (above wd-ramguard's 25 GB floor and
far above as2-memguard's 2 GB shed point, so wd2 is always shed first; memguard's config is unchanged). `start`
refuses below 33 GB.

```
cd ~/ce_replaywd
sudo python3 ops/strixhalo/waydroid2/wd2.py start | stop | status
sudo python3 ops/strixhalo/waydroid2/wd2.py sh "am start -n com.supercell.clashofclans/com.supercell.titan.GameApp"
sudo python3 ops/strixhalo/waydroid2/wd2.py route-on | route-off   # DNAT tcp 9339 from waydroid1 only -> relay 127.0.0.1:19339
sudo python3 ops/strixhalo/waydroid2/wd2.py remove                 # stop + delete the wd2 binder devices
sudo rm -rf /var/lib/waydroid2 ~/.local/share/waydroid2            # then: delete instance + guest account
```
Screenshots: `wd2.py sh "screencap -p /data/local/tmp/s.png"`, then `sudo cat ~/.local/share/waydroid2/data/local/tmp/s.png`.
Relay flow and the sudo sampler: ClashReplays/LINUX_RUNTIME.md. 2026-11-22 18:22-18:35 CST: booted, Clash 19.32.4
loaded (hardware GL, no protector error), replay 12/12320423178 fetched; wd2 stopped afterwards.

**Continuous 19.32.4 collection (from 2026-11-22 19:35 CST).** wd2 is no longer left running: the driver boots it
only for a ~35 s login (caps memory.high 2G / max 3G / swap 2G: ~2.0 GB cgroup, 1.3 GB anon, vs 4.8 GB uncapped),
the relay then *detaches* the session (sends the game's keep-alives itself), and wd2 is stopped, so a fetching session
costs only the relay process (~35 MB for all workers). Logins wait for MemAvailable >= 32 GB (stop floor 28.5 GB +
3.5 GB). A root watchdog (`wd2-watchdog`) stops our containers on a fleet system_server pid change, the binder
"undelivered TRANSACTION_COMPLETE" signature or a fleet binder-error burst, and alerts `~/clashllm-data/alerts.jsonl`.
```
cd ~/ce_replayfetch && ops/strixhalo/waydroid2/replays19x.sh status | start | stop [all]
```
Data `~/ClashData/replays19x` (archive + extraction cursor, shard 12 ascending from 12320431703; driver.jsonl,
watchdog.jsonl). Details: ClashReplays/LINUX_RUNTIME.md ("Collector"). Never pause it without asking the user.

**Scale-up (2026-11-22 21:20-22:40 CST).** All sessions now pace at 0.25 s (the relay floor; 20 sessions = 66k, 36 = 114k
replays/h, 0 rate limits); the extraction cursor and archive index are WAL (`synchronous=NORMAL`) since the
FULL-fsync commit per ID had capped the total. The config lists 40 relay workers (ports 19339, 19361-19399); the
driver (`DRIVER_ARGS="--sessions N --make-guests"`) makes a fresh guest account in wd2 for any worker below N without
an account slot (age gate, ToS, privacy recognised from screencap pixels), so adding accounts is a driver restart,
not a serve restart. The serve unit is MemoryMax 2G / CPUQuota 200%; its relay cipher runs in numpy since 22:33
(it had become CPU-bound at ~36 sessions). Numbers per step: ClashReplays/LINUX_RUNTIME.md ("0.25 s and more accounts").

**Fleet incident seen during that window (not caused by wd2, not touched):** from 18:10 CST the fleet's adb
`screencap` timed out; at 18:24:35 the fleet daemon force-stopped its own Clash; at 18:26:17 its system_server was
killed by the Android watchdog (blocked in AMS / display) and has boot-looped every ~74 s since, main thread stuck
in `SurfaceControl.nativeGetCompositionDataspaces` (fleet SurfaceFlinger/hwcomposer hung). It kept looping after
wd2 was stopped (18:35). Recovery needs a fleet session restart, which is the fleet owner's call.

## Memory optimisation and a second fleet lane (2026-11-29 22:24-23:10 CST)

Asked: can AS2 run a second ClashLLM fleet Waydroid lane while keeping MemAvailable >= 45 GB for clashjobs (wmgen
6 workers ~1.5-2.2 GB each, gen12-gen lanes ~3 GB each, R1 eval benches ~20 GB) and the memguard floors?

**Measured (read-only, PSS from smaps_rollup, cgroup v2 stats; 22:24-22:50 CST, fleet live):**

| component | steady | peak seen |
|---|---|---|
| fleet Android container `lxc.payload.waydroid` | cgroup 2.8-4.2 GB = anon 1.33-1.6 GB + file 1.4-2.4 GB; PSS 2.67 GB (game 0.74, Google apps 0.86, rest 1.07) | 4.86 GB (memory.peak since the 22:22 session start) |
| the game (`com.supercell.clashofclans`) | PSS 0.74 GB, RSS 0.94-0.97 GB, 620 MB non-zero anon | - |
| wd-weston | 70 MB | - |
| clashllm-fleet cgroup (daemon 0.6 GB + bf_worker 0.76 GB + planner) | 1.3 GB anon, 4.4-8.8 GB with cache | 11.5 GB / 7.6 GB anon during one attack search; memory.peak 17.2 GB at MemoryHigh 16G since 11-28 22:40 (17114 high events) |
| zram0 (8G zstd, prio 100) | 0.7 GB data -> 0.27 GB compressed (2.6x) | swap 12 GB used during the 11-24/27/28 sheds |
| slab | 18 GB, 16 GB of it reclaimable (13 GB ext4_inode_cache, 12M inodes) | counted in MemAvailable; not a problem |

Sheds in the last week (11-24 04:39, 11-27 19:38 + KILL, 11-28 04:19, 11-28 16:52 + KILL) were all job-driven
(usable 16-24 GB, swap 11-12 GB used); the fleet is the victim, not the cause.

KSM (already `run=1`, but nothing is madvised: 328 pages sharing): a read-only page-hash scan of all 89 fleet Android
processes (`/proc/PID/pagemap` + `/proc/PID/mem`) finds 1.29 GiB of distinct non-zero anon frames, of which only
68 MiB are duplicates, plus 42 MiB zero pages: **~110 MB (4%) per instance**. Across two instances the upper bound is
the game's pointer-free pages, 242 MB (39% of its anon); realistic total for two lanes ~0.2-0.4 GB. `MemoryKSM=yes`
(systemd 259, kernel 7.0) sets merge-any and it survives fork+exec (tested with a throwaway `systemd-run`), so it would
apply to the whole Android tree, but only after a waydroid-container.service restart. Not enabled: the gain does not
justify a fleet restart; do it together with a lane-2 bring-up (below).

**Changed (each reversible):**

1. Six unneeded Android packages disabled in the fleet instance (`pm disable-user --user 0`):
   `com.google.android.googlequicksearchbox`, `com.google.android.projection.gearhead`, `com.google.android.apps.restore`,
   `com.stevesoltys.seedvault`, `org.lineageos.waydroidupdater`, `com.android.printspooler`. Container anon
   1442 -> 1337 MB, processes 89 -> 85, Android PSS 2.67 -> 2.29 GB. GMS, Play Store, webview, launcher, systemui kept
   (game login / rendering). Undo:
   `sudo lxc-attach -P /var/lib/waydroid/lxc -n waydroid --clear-env -- /system/bin/sh -c "pm enable <pkg>"`.
2. Fleet container memory cap: as2-memguard (ClashEngineering 2bac7c28, `cg_caps`, off by default) now writes
   `/etc/ai-server-2/memguard.json` = `{"cg_caps": {"lxc.payload.waydroid": {"memory.high": "6G", "memory.max": "8G"}}}`
   onto the LXC cgroup whenever it exists and differs (LXC recreates it at every session start with `max`), logs
   `CAP ...` to /var/log/as2-memguard.log, and counts that cgroup for the "at memory.high: not shedding" PSI note.
   Peak seen 4.86 GB, so the cap only bites on a runaway. Undo: `sudo rm /etc/ai-server-2/memguard.json` (or drop the
   key), then `echo max | sudo tee /sys/fs/cgroup/lxc.payload.waydroid/memory.{high,max}`; old binary
   `/usr/local/sbin/as2-memguard.bak-1129`.

Not changed, on purpose: dalvik heap props (the game is native; Java heaps are small), LMK minfree (Android sees the
host's 112 GB, so lmkd never kills; the cgroup cap is the real limit), animations (no memory effect; the fleet's
timings were tuned with them on), zram size (8G is ample outside job-driven pressure), the planner recycle threshold
(the 7.6 GB search peak is freed when the search ends; the leak recycling works). `~/waydroid-coach/ramguard.sh`
(wd-ramguard) still names `clashllm-daemon`, which no longer exists, so below 25 GB it only stops wd-session; the
fleet planner is not killed by it (memguard covers that).

**Second fleet lane: incremental cost (estimate from the numbers above and wd2's 11-22 runs: uncapped peak 4.8 GiB with
Clash loaded):** Android ~1.4 GB anon + ~1.5 GB cache steady (cap memory.high 4G / max 5G, swap allowed), weston
0.07 GB, a second live view ~0.06 GB; the daemon itself is shared. Typical **+3 GB**, **+4-5 GB at peak**, plus
**+7 GB** more if both lanes run an attack search at once (one planner at a time keeps it at +5 GB).
Go/no-go and the setup: ClashEngineering docs (STATUS / ops notes) and the 11-29 memopt report; short form:
- GO on memory when the planner is serialised across lanes (or `CLASHLLM_PLANNER_PROCS` capped for lane 2) and lane 2
  is the first thing shed: own guard, start >= 54 GB MemAvailable, stop < 45 GB, so the 45 GB bench reserve holds.
  Shed order: lane 2 (45 GB) -> wd2 (28.5 GB) -> fleet lane 1 (wd-ramguard 25 GB, memguard 2 GB / PSI).
- Binder: lane 2 must get its own binderfs devices (`<lane>-{binder,vndbinder,hwbinder}`, as wd2.py does), own LXC
  name/dir, bridge/subnet, weston socket and data dir. memguard: lane-2 units first in `shed_units`, last in
  `restore_order`, and a `cg_caps` entry for its cgroup. wd2-watchdog: its lxc name must be treated as protected
  (another fleet) for wd2 trips and as "ours" (expendable) for lane-1 trips; today `OURS = ("waydroid2",)` would
  misattribute lane-2 binder lines as "unknown".

## Fleet lane 2 (wdlane2, 2026-11-30)

The user approved a second ClashLLM fleet Waydroid lane (11-30 14:00 CST): one lane caps at ~15 visits/h under the
1-switch-per-4-min pacing. wd2 was **not** repurposed, because the replay collector is running (replays19x-driver/serve
active since 11-28 21:52) and uses it for logins. Lane 2 is a fresh, third instance driven by the same controller
code: `ops/strixhalo/waydroid2/wd2.py --instance lane2` (ClashEngineering fa164677 + 1bef0344), installed root-owned as
**`/usr/local/sbin/wdlane`**. The collector's copy in `~/ce_replayfetch` and the default `wd2` profile are unchanged.

| | fleet lane 1 | wd2 (collector) | **lane 2** |
|---|---|---|---|
| LXC | `waydroid`, `/var/lib/waydroid/lxc` | `waydroid2` | `wdlane2`, `/var/lib/wdlane2/lxc` (cgroup `lxc.payload.wdlane2`) |
| binder | `anbox-*` | `wd2-*` | `/dev/binderfs/wl2-{binder,vndbinder,hwbinder}` |
| network | `waydroid0` 192.168.240.0/24 | `waydroid1` .241 | bridge `wdlane2` 192.168.242.0/24, own dnsmasq, **fixed lease 192.168.242.112** (hwaddr 00:16:3e:f9:d3:52), iptables-legacy rules tagged `wl2` |
| adb | 192.168.240.112:5555 | (lxc-attach only) | **192.168.242.112:5555** (host key authorised: lane 1's adb_keys) |
| weston | `wayland-wd` | `wayland-wd2` | `wayland-wl2` (transient user unit `wl2-weston`, 1600x900 headless gl kiosk) |
| data | `~/.local/share/waydroid/data` | `~/.local/share/waydroid2/data` | `~/.local/share/wdlane2/data` (clone of lane 1, below) |
| units | waydroid-container, wd-session | wd2-container, wd2-guard | `wl2-container` (`MemoryKSM=yes`), `wl2-guard` |

Caps (LXC config, also enforced by memguard `cg_caps`): memory.high 4G, memory.max 5G, swap.max 2G, cpu.max 4 cores,
cpu.weight 50. Floors: `start` refuses below MemAvailable 54000 MB; `wl2-guard` stops lane 2 once MemAvailable has been
< 45000 MB for 20 s in a row, or at once < 40000 MB (11-30 14:09 a 2 s dip to 44.3 GB from a wd2 login peak stopped it
two minutes after boot; hence the 20 s). Boot measured: cgroup ~3.9 GB during first boot (dexopt), ~2.3 GB idle on
the launcher after the clone boot.

**Game and Switch ID list.** The SCID prefs (`com.supercell.id.scid_plugin.ScidPlugin.xml`,
`com.supercell.id.util.SharedDataStorage.xml`) are androidx EncryptedSharedPreferences, i.e. bound to the app's
Android Keystore key (per uid), so an app-data copy alone would not carry the remembered accounts. Lane 2's data dir
is therefore a **full rsync clone of lane 1's** (`rsync -aHAX --numeric-ids`, two passes, ~10 s, 14:07 CST) excluding
`local/tmp` (never copied: the user's fs/Frida lives there in lane 1), app `cache`/`code_cache`, dropbox,
tombstones, anr. Same Clash install (19.32.4, uid 10146), keystore, Switch ID list, adb key, Android ID / GMS identity
(both lanes look like the same device behind the same IP). The fresh first-boot data is kept at
`~/.local/share/wdlane2/data.fresh1130`. `/var/lib/wdlane2/cloned_from.json` records the copy: lane 1 was on
**nemo39** then, so lane 2's client stored session is nemo39. **Clash was never launched in lane 2** by the bring-up
(launcher on top, `pidof` empty): its stored login is a lane-1 account and a launch would take that account's session.
The first launch belongs to the fleet's lane-2 daemon after it has claimed the account it switches to.

```
sudo -n /usr/local/sbin/wdlane --instance lane2 start | stop | status | sh "<android shell line>"
#   status prints 'lane2: lxc RUNNING ...' and 'STATUS instance=lane2 lxc=... serial=192.168.242.112:5555 mem_mb=.. avail_mb=..'
adb connect 192.168.242.112:5555      # as taiwong, no prompt
sudo sh ~/ce_fleetlane2/ops/strixhalo/waydroid2/install_wdlane.sh    # reinstall wdlane after a wd2.py change
```

**memguard** (`/etc/ai-server-2/memguard.json`, backup `memguard.json.bak-1130`, old binary
`/usr/local/sbin/as2-memguard.bak-1130`): `cg_caps` gains `lxc.payload.wdlane2` 4G/5G, and the new `lane2` key turns on
the shed-first lane: usable < 45 GB for 20 s -> `clashllm-fleet-lane2.service` (user unit) gets a graceful stop (the
slot finishes), then the container is stopped once that unit is down / after 300 s / at once below 40 GB; every host
shed stops lane 2 first. Lane 2 is restored last: its unit restarts only after usable stayed >= 54 GB with calm PSI
for 300 s (the daemon then starts the container). Shed order now: lane 2 (45 GB) -> wd2 (28.5 GB) -> lane 1
(wd-ramguard 25 GB, memguard 2 GB / PSI). Log lines `LANE2 ...` in /var/log/as2-memguard.log.

**wd2-watchdog** runs the lane-2-aware code from the server worktree `~/ce_fleetlane2` through the drop-in
`/etc/systemd/system/wd2-watchdog.service.d/lane2.conf`. Lane-2 pids (live or cached) and unattributed lines inside
lane 2's own start/stop window (`/run/wdlane2/{starting,stopping}`) count as `lane2`: never in the lane-1 burst, never
a trip. A lane-1 trip while lane 2 is up (or stopped < 180 s ago) also stops lane 2 (expendable). A lane-2 Android
restart outside its own window while wd2 is up stops wd2 (lane 2 protected) and writes the usual TRIPPED marker.

**KSM on lane 1: not done.** It needs a `waydroid-container.service` restart (lane 1 down ~1-2 min), worth ~0.1-0.2 GB.
When it is done, between fleet slots: `sudo systemctl edit waydroid-container` -> `[Service]` `MemoryKSM=yes`, then
`sudo systemctl restart waydroid-container` and the stale-session runbook above. Lane 2 has it from its first start.

Observed during bring-up (14:04-14:20 CST): lane 1 system_server unchanged (pid 330 in-container) throughout. The
binder_linux "undelivered transaction ... process died" / "send failed reply" lines in dmesg come from wd2's
cgroup (the collector's login cycle; they were there before lane 2 started); none attributed to lane 1.

**Undo (all of lane 2):**
```
systemctl --user disable --now clashllm-fleet-lane2          # the fleet side (owned by the fleet lane agent)
sudo /usr/local/sbin/wdlane --instance lane2 remove          # stop + delete the wl2-* binder devices
sudo rm -rf /var/lib/wdlane2 ~/.local/share/wdlane2 /run/wdlane2
sudo rm /usr/local/sbin/wdlane /usr/local/sbin/wdlane.bak
# memguard: back to the 11-29 config and binary
sudo cp /etc/ai-server-2/memguard.json.bak-1130 /etc/ai-server-2/memguard.json
sudo cp /usr/local/sbin/as2-memguard.bak-1130 /usr/local/sbin/as2-memguard && sudo systemctl restart as2-memguard
# watchdog: back to the collector's own copy
sudo rm /etc/systemd/system/wd2-watchdog.service.d/lane2.conf && sudo systemctl daemon-reload && sudo systemctl restart wd2-watchdog
git -C ~/ClashEngineering worktree remove ~/ce_fleetlane2
```
No sudoers change was needed (taiwong already has NOPASSWD sudo).

### Lane 2 canary, 2026-11-30 14:56-15:00 CST: lane 1 crashed, lane 2 OFF again

- Fleet side (ClashEngineering, live on lane 1 since 14:55 as `agent/lane2-live` a9b5f3a9 = A's r5-live 4eb5df8d + lanes;
  origin/main c4b183a1 + follow-ups): `clashllm/fleet/lanes.py` (cross-lane account holds under flock, lane-2 allowlist
  `~/clashllm-data/fleet/lanes/lane2/ENABLED`, seed login `.../lane2/seed.json`), `lanedev.py` (lane-2 Device: maps
  lane-1 host commands onto `/usr/local/sbin/wdlane --instance lane2`, refuses the rest), per-lane state/active/
  driver-lock files, game pid picked by LXC cgroup, sudo memread carries `CLASHLLM_LANE`, own adb server port 5038.
  User unit `~/.config/systemd/user/clashllm-fleet-lane2.service` (checkout `~/ce_clashllm_lane2` follows lane 1's HEAD).
- 14:56 lane 2 started its client on the seed login nemo39 and switched to nemo23 at 14:57 (45 s; the cloned Switch
  ID list works). **14:57 lane 1's system_server died** (watchdog trip "fleet system_server pid 161355 -> None",
  binder "undelivered TRANSACTION_COMPLETE" during a bring-up; it stopped wd2 and lane 2). At 14:56:00 another Android
  instance was being torn down too (wd2 collector login cycle), so three instances were starting/stopping at once and
  the cause cannot be pinned to lane 2 alone. iGPU VRAM was fine (0.4 of 16 GB). Lane 1's daemon recovered by itself
  (Waydroid restart, adb reconnect): next verified switch 15:12 (~15 min lost). Second time (after wd2 on 11-22) that
  lane 1's system_server died while another Android instance was starting.
- State left: `clashllm-fleet-lane2` disabled + inactive, `~/clashllm-data/fleet/lanes/lane2/daemon.STOP` present,
  container `wdlane2` STOPPED, lane-2 holds released (its stored login is nemo23; on restart the daemon re-adopts it
  and waits while lane 1 holds it). Lane 1 runs the lane code with no other lane, i.e. behaves as before.
- To retry (user's decision): `rm ~/clashllm-data/fleet/lanes/lane2/daemon.STOP; systemctl --user start clashllm-fleet-lane2`
  (the daemon starts the container itself). Safer retry: only while the wd2 collector is not cycling logins, and watch
  `journalctl -u wd2-watchdog -f` + lane 1's system_server pid for 30 min.
- Full undo of the fleet side: `systemctl --user disable --now clashllm-fleet-lane2; rm ~/.config/systemd/user/clashllm-fleet-lane2.service;
  git -C ~/ClashEngineering worktree remove ~/ce_clashllm_lane2; rm -r ~/clashllm-data/fleet/lanes` (lane 1 needs no
  change: without `CLASHLLM_LANE` and without holds it behaves exactly as before). Infra undo: the list above.

### Lane 2 retry, 2026-12-01 00:47-01:28 CST: lane 1 did not crash, lane 2 is memory-bound

User-approved (12-01 00:30 CST): stop the collector driver and retry lane 2 with the 5 canary accounts.

- **Collector driver stopped.** `replays19x-driver` had been active since 11-28 21:52 even though the user paused
  the collector on 11-28 05:35. It was cycling wd2 logins, and every one failed ("wd2 did not boot"; 631
  `login-failed` in driver.jsonl, none ok since 11-28 21:20). At 00:47 CST: `systemctl --user stop` + `disable`, then
  `wd2.py route-off` + `wd2.py stop`. The `waydroid2` container is STOPPED. Left as they were: replays19x-serve,
  replays19x-memlog, the drivesync timer and wd2-watchdog. Restart only when the user asks
  (`replays19x.sh start` + `systemctl --user enable replays19x-driver`).
- **Why wd2 never booted: it was on the NVIDIA card.** The collector's wd2.py (`~/ce_replayfetch`, 8c9c5050)
  hardcodes `/dev/dri/renderD128` (config_nodes + `gralloc.gbm.device`). Since the RTX 4060 Ti went in on 11-28,
  renderD128 is the NVIDIA card (vendor 0x10de), and the AMD iGPU is renderD129. wd2's surfaceflinger aborted (SIGABRT)
  on every boot, so the Android instance looped through bring-up and teardown for ~3 min per login, around the clock.
  The lane-2 wd2.py (1bef0344) already picks the AMD render node. Before resuming the collector, move
  `~/ce_replayfetch` to a wd2.py that has that lookup.
- **Every recent lane-1 system_server death happened during a wd2 boot loop:** 11-29 03:52 and 06:37,
  11-30 14:57 and 23:39 (watchdog.jsonl trips "fleet system_server pid changed", each with `stopped: ["waydroid2"]`).
  Lane 2 was up only at 14:57. The 23:39 one had lane 2 off: the kernel log shows wd2's surfaceflinger SIGABRT
  plus a burst of `binder_linux: send failed reply / undelivered transaction ... process died` at 23:38:33, and lane 1
  died about 60 s later. All instances share one binder_linux driver (separate binderfs devices, one global
  debugfs/transaction table). So the likely mechanism is a crashing instance's binder teardown storm hitting
  lane 1, not lane 2 itself. It is not proven at the code level.
- **Lane-1 baseline before the start:** system_server host pid 842673 (in-container 331, up since 11-30 23:41),
  crash buffer empty since that boot, binder stats BR_FAILED_REPLY 2, MemAvailable 47-67 GB.
- **Lane 2 start:** 00:58:16. The start waited for MemAvailable >= 55 GB for 30 s (`~/l2start.sh`), because jobs hold
  it at 43-50 GB. Android was up at 00:58:23. Lane 2 switched to nemo6 at 00:59:22 (41 s, the step that preceded the
  11-30 crash) and finished that slot. It switched to nemo39 at 01:06:11 and finished that slot too. 2 slots in 9 min.
  Kernel log: 2 binder lines, both lane 2's own bring-up. Watchdog: `{"lane2": 7}` binder lines, no trip.
- **memguard shed lane 2 at 01:07:30** (usable 44.8 GB < 45 GB for 20 s), first the unit, then the container. That is
  the designed shed order, and no lane-1 effect followed.
- **Lane 1 across 00:48-01:28:** system_server 842673 the whole time (5 s samples). No FATAL EXCEPTION, ANR or
  `system_server` crash lines in its crash/system logcat. No watchdog trip. Lane 1 kept slotting.
- **Throughput:** `python -m clashllm.fleet.utilisation --hours 1` read 10 slots/h, builders 27.0% at 00:47, and
  15 slots/h, builders 29.8% at 01:28. The 15 include lane 2's 2 slots, so lane 1 alone did ~13/h. Part of that rise is
  r10's farm cap, not lane 2.
- **Lane 2 was not grown to half the fleet: memory, not stability, is the limit now.** MemAvailable from 00:48 to
  01:28 (clashjobs: wmgen x6, wm train, gen2r2, archdraw) was >= 54 GB in 10% of samples and < 45 GB in 6%. With
  lane 2's +3-5 GB, it sits on the 45 GB shed line. Lane 2 earns its slots only when the jobs leave >= ~55 GB.
- **State left:** `clashllm-fleet-lane2` inactive (stopped by memguard, still enabled for memguard restore), no
  `daemon.STOP`, ENABLED = the 5 canaries. memguard restarts lane 2 by itself once usable stays >= 54 GB with
  calm PSI for 300 s. The safety net `lane2-retry-mon` (user unit, `~/l2mon.sh`, logs in `~/lane2_retry_1201/`) still
  runs: it writes `daemon.STOP`, stops the unit and the container on any lane-1 system_server change. Stop it with
  `systemctl --user stop lane2-retry-mon`. To keep lane 2 off for good: `touch ~/clashllm-data/fleet/lanes/lane2/daemon.STOP`.
- **Next:** (1) fix the collector's render node before it runs again. (2) Grow lane 2 past the canaries only when job
  memory leaves room, for example a smaller lane 2 (Google apps disabled as on lane 1, memory.high 3G), or when
  the wmgen fleet is not running. Lane 2 with 25 accounts that is shed every few minutes would mostly burn switches.

## Lane 2 slimmed + AS2 memory floor 45 -> ~10 GB (2026-12-01 01:40-02:00 CST)

**Lane 2 slim (measured):** the six apps (googlequicksearchbox, gearhead, apps.restore, seedvault, waydroidupdater,
printspooler) were disabled in wdlane2 at 01:46 through `wdlane --instance lane2 sh pm disable-user --user 0 <pkg>`
(script `~/l2slim.sh`, log `~/lane2_slim_1201/slim.log`; persists in the lane-2 data dir). Lane-2 cgroup, 2.5 min
after boot with Clash loaded: before 2598 MB (anon 1389, file 1030, 98 procs, peak 2635), after 2615 MB (anon 1407).
No change, because on a fresh boot those apps were not yet resident (lane 1 saw -105 MB anon only after hours of use).
Expect the saving to show later, not at boot. Caps left at memory.high 4G / max 5G (peak 2.6 GB at 2.5 min, 4.8 GB
uncapped earlier): not tightened without a longer-run peak. Undo: `pm enable <pkg>` the same way.

**User decision 01:40 CST: the 45 GB AS2 floor drops to ~10 GB.** Changes (shed order lane 2 -> main fleet lane 1 -> never
a capped clashjob):
- clashjobs `mem_reserve_gb` 32 -> 10 (lead, `~/clash-jobs/config.json.bak-20261201-floor`).
- `/etc/ai-server-2/memguard.json` (backup `.bak-20261201-floor`): `lane2` stop 12 / hard 8 / start 18, `psi_usable_gb`
  25 -> 12 (PSI-only shed of lane 1), `restore_gb` 40 -> 16. Built-in shed_gb 2 / kill_gb 1 for lane 1 unchanged.
- `~/waydroid-coach/ramguard.sh` (wd-ramguard; backup `.bak-20261201-floor`): floor 25600 -> 10240 MB (it stops wd-session,
  i.e. lane 1; at 25 GB it would have shed lane 1 before lane 2).
- `/usr/local/sbin/wdlane` lane-2 profile (backup `wdlane.bak-20261201-floor`; repo wd2.py, merged): STOP 45000 -> 12000,
  START 54000 -> 18000, HARD 40000 -> 8000. **This was a third, separate guard:** at 01:50 it stopped lane 2 (usable
  35 GB < 45) five minutes after memguard (12/18) had started it. The three floor sets must agree.
- as2gpu.py MEM_START/MEM_STOP 45/42 -> 16/12, `clashlab.wm.gen --floor-gb` default 45 -> 10 (wm_gen.sh note), merged
  f262844c and deployed to AS2. Running processes keep the old values until restarted (as2gpu.service would interrupt
  its filler job, so it was not restarted; wmgen workers pick up 10 at their next round).
- Not changed: wd2 (paused collector) floors 28.5/33 GB; train_guard / other scripts that mention 45.
- Undo: restore the `.bak-20261201-floor` files, `systemctl --user restart wd-ramguard`, revert the repo commits.

**Collector fix:** wd2.py (origin/main ac5c8d33) picks the AMD render node by driver (amdgpu), test in tests/test_wd2.py;
`~/ce_replayfetch` fast-forwarded to it (detached HEAD). Collector still paused; wd2 not started.

## Fleet lanes 3-5 (2026-12-01 14:20-15:50 CST)

User 12-01 14:00 CST: "Let's go 5, it's fine" (accepts five lanes behind the one home IP, each at one switch per 4 min).
Code: ClashEngineering main 5c54bfc6 + d54c8998 (live via `agent/clashllm-r15-lanes-live` 90b6738b, then the r15 agent's
`agent/clashllm-lanefix-live` 3182b57c and later live branches, which all carry it).

| lane | LXC / cgroup | bridge, fixed lease (adb) | adb server | binder | weston | data | unit |
|---|---|---|---|---|---|---|---|
| 1 | `waydroid` | waydroid0 192.168.240.112 | 5037 | anbox-* | wayland-wd | ~/.local/share/waydroid/data | clashllm-fleet |
| N=2..5 | `wdlaneN` / `lxc.payload.wdlaneN` | `wdlaneN` 192.168.24N.112, hwaddr 00:16:3e:f9:d3:5N | 5036+N | `wlN-*` | wayland-wlN (`wlN-weston`) | ~/.local/share/wdlaneN/data | clashllm-fleet-laneN |

Each lane: container unit `wlN-container` (MemoryKSM=yes), guard `wlN-guard`, caps memory.high 4G / max 5G / swap 2G,
cpu.max 4 cores, cpu.weight 50, start marker `/run/wdlaneN/{starting,stopping}`, checkout `~/ce_clashllm_laneN` (the
prestart moves it to lane 1's HEAD; a lane-1 RELOAD carries every lane).

**Floors (the three guard sets agree; highest lane shed first, lane 1 last):**

| | stop (20 s below) | hard (at once) | start / restore |
|---|---|---|---|
| lane 5 | 18 GB | 14 GB | 24 GB |
| lane 4 | 16 GB | 12 GB | 22 GB |
| lane 3 | 14 GB | 10 GB | 20 GB |
| lane 2 | 12 GB | 8 GB | 18 GB |
| lane 1 | memguard built-in 2 GB / PSI (psi_usable_gb 12), wd-ramguard 10 GB | | restore_gb 16 |

- `wdlane` (wd2.py `lane_profile(n)`; floors 12/18/8 GB + 2 GB per lane) enforces them in `wlN-guard` and at `start`.
- as2-memguard: new key `"lanes": {"lane2": {...}, ..., "lane5": {...}}` (the old `"lane2"` key still works), one
  shed-first state machine per lane (`LANEN ...` log lines); a host shed stops every secondary lane, highest first;
  `cg_caps` has `lxc.payload.wdlane2..5` 4G/5G.
- **Clone + seed:** `sudo wdlane --instance laneN clone [--force]` = two `rsync -aHAX --numeric-ids --delete` passes of lane
  1's data dir (stopped lane only; excludes `/data/local/*` (the user's fs/Frida and tools; Android recreates
  /data/local/tmp), app cache/code_cache, dropbox, tombstones, anr; `/var/lib/wdlaneN/cloned_from.json`). The clone's
  stored login is lane 1's account of that moment: `~/lanes5_1201/clone_lane.sh N` waits until lane 1 is settled
  (no switch target), clones, re-checks and writes `fleet/lanes/laneN/seed.json`. The lane's first client start waits
  ("stored login X held by lane1") until lane 1 has left X.
- **Unit:** `bash ~/ce_clashllm/clashllm/systemd/install-fleet-lane.sh N` renders `clashllm-fleet-laneN.service` from the
  lane-2 unit (CLASHLLM_LANE=laneN, ANDROID_ADB_SERVER_PORT=5036+N, CLASHLLM_PLANNER_PROCS=1); not enabled (memguard
  restore and hand starts use `systemctl --user start`).
- **Accounts:** `~/clashllm-venv/bin/python -m clashllm.fleet.lanes rebalance lane1 lane2 lane3 lane4 lane5` deals the
  urgency order (scheduler.urgency) round-robin over the lanes and writes lanes 2-5's `ENABLED` (old list kept as
  `ENABLED.bak-MMDD-HHMM`); lane 1 keeps "all not held", so the accounts of a shed lane are still played. Holds
  (`lanes show`) keep every account on one lane at a time. A secondary `ENABLED` may also be `*` (every account).
- **wd2-watchdog** now runs from `~/ce_fleetlanes5` (drop-in `wd2-watchdog.service.d/lane2.conf`): binder lines are
  attributed per lane (`lane3`...), lane lines never count for the lane-1 burst rule, and **only a lane that started
  < 300 s ago is a suspect**: a lane-1 trip (or a lane's own system_server change outside its window) stops the
  suspects, newest first, with `/var/lib/wdlaneN/start.blocked` (wd2.py start refuses) + `daemon.STOP` + unit stop.
  Steady lanes are left alone: before this, lane 2 was stopped on every lane-1 self-heal (06:56, 10:08, 13:55, 14:18
  today; game crash -> recover_game x3 -> Waydroid restart). Clear a block after looking:
  `sudo rm /var/lib/wdlaneN/start.blocked; rm ~/clashllm-data/fleet/lanes/laneN/daemon.STOP; systemctl --user start clashllm-fleet-laneN`.

**Found and fixed on the way: secondary lanes played on lane 1's screen (since lane 2 went live 11-30).** At 14:34 lane 3
switched its own client to nemo5 (adb screencap of 192.168.243.112 showed Nemo5), but every observation of its session
was lane 1's screen (BarRacuda1; `accounts/nemo5/shots/1796157493.jpg`): `Daemon.env` built `LocalEnv(account)`, i.e.
`Device(acct.serial)` = lane 1, so lanes 2/3 screenshotted and sent input to lane 1, caught only by the wrong-account
guard (lane 2: 138 "refused: logged in as ..." today; its 15-17 slots/h were mostly hollow, and its exempt actions'
taps landed on lane 1). Lanes 2 and 3 were stopped 14:40-14:54; the r15 agent's fix (FleetAccount.serial lane-aware,
Daemon.env gets the daemon's device; main 0c29786d) went live 14:52 as lanefix-live. After it: 0 wrong-account
refusals, and `ps` -> cgroup shows each lane unit's adb talking only to its own serial.

**Bring-up (staged, 20 min each; monitor `lanes5-mon`, 10 s samples in `~/lanes5_1201/mon.jsonl`):** lane 3 container
14:33:27 (daemon on lane 1's screen until 14:40, then stopped; Android left up; daemon again 14:54 on the fix), lane 4
15:02:08, lane 5 15:24:47 (each first client start waited a few minutes for lane 1 to leave the seed login). Over
14:29-15:45: **system_server unchanged on every lane** (lane 1 5982, lane 2 49569, lane 3 191344, lane 4 500067, lane 5
649606), no watchdog trip, no memguard LANE/SHED line; kernel binder_linux lines: 14 in 76 min, each lane's own
bring-up (1 each) plus two "undelivered transaction, process died" app-restart groups (14:43, 15:34, 3-6 lines);
iGPU busy (card1 gpu_busy_percent) 8-17 % with 2 lanes -> mean 21.6 %, p95 26, max 30 % with 5; VRAM 3.4 -> 8.6 GB
max of 16; MemAvailable min 51.4 GB, median 64.7 GB with five lanes and the clashjobs load.

**Memory per lane (15:26-15:45, MB, median / max):** containers lane1 1882/2432, lane2 1538/1632, lane3 2240/2358,
lane4 1918/2024, lane5 1819/2079; daemons lane1 1342/7401 (planner search), lane2 1759/2610, lane3 652/1351,
lane4 466/1335, lane5 367/1102. So ~2.0 GB container + 0.5-1.8 GB daemon per secondary lane.

**Accounts:** `rebalance lane1..lane5` at 15:22 = 10 per lane by urgency deal (lanes/laneN/ENABLED; lane 1's 10 are
implicit). Throughput, `python -m clashllm.fleet.utilisation` + `~/lanes5_1201/vph.py` (slot_done per lane from
picks.jsonl) + verified switches from the journals:

| | before (13:16-14:16, lanes 1+2, lane 2 hollow) | after (15:25-15:46, 5 lanes, 21 min) |
|---|---|---|
| verified account switches | 20/h (lane1 8, lane2 12) | ~31/h (lane1 1, lane2 3, lane3 3, lane4 2, lane5 2 in 21 min) |
| slots/h (utilisation) | 26.0 (1 h at 14:16) | 54.5 (0.33 h at 15:45); 40.0 over the mixed last hour |
| builders busy | 14.7 % (1 h at 14:16) | 33.4 % (0.33 h); 27.3 % over the mixed last hour |

The "after" window is short and overlaps other agents' farm changes (long farm visits: lane 1 did one switch in 21 min),
so take it as direction, not a measured gain; re-read `utilisation --hours 6` once all five lanes have run a few hours.
Files: `~/lanes5_1201/util_before_1416.txt`, `util_after_1546.txt`.

**Undo:**
```
# one lane (N = 3..5), keep its data:
touch ~/clashllm-data/fleet/lanes/laneN/daemon.STOP; systemctl --user stop clashllm-fleet-laneN
sudo /usr/local/sbin/wdlane --instance laneN stop
# remove it for good:
rm ~/.config/systemd/user/clashllm-fleet-laneN.service; systemctl --user daemon-reload
sudo /usr/local/sbin/wdlane --instance laneN remove; sudo rm -rf /var/lib/wdlaneN ~/.local/share/wdlaneN
~/clashllm-venv/bin/python -m clashllm.fleet.lanes release laneN; git -C ~/ce_clashllm worktree remove --force ~/ce_clashllm_laneN
# back to 2 lanes' accounts: restore lanes/lane2/ENABLED from ENABLED.bak-1201-1428 (5 canaries) or rebalance lane1 lane2
# infra back to the lane-2-only state:
sudo cp /usr/local/sbin/wdlane.bak-1201-lanes5 /usr/local/sbin/wdlane
sudo cp /usr/local/sbin/as2-memguard.bak-1201-lanes5 /usr/local/sbin/as2-memguard
sudo cp /etc/ai-server-2/memguard.json.bak-1201-lanes5 /etc/ai-server-2/memguard.json && sudo systemctl restart as2-memguard
sudo cp ~/lanes5_1201/wd2-watchdog-lane2.conf.bak /etc/systemd/system/wd2-watchdog.service.d/lane2.conf
sudo systemctl daemon-reload && sudo systemctl restart wd2-watchdog
# monitor used for the bring-up (root transient unit): sudo systemctl stop lanes5-mon   (log ~/lanes5_1201/mon.jsonl)
```

## Fleet lanes 9-10 (2026-12-04 07:04-08:38 CST)

User 12-04 ~06:30 CST: scale the fleet from 8 to 10 lanes. Lanes 6-8 went up 12-02/03 (lane 8 first hit a full root fs
and a memguard shed at 00:58 after four lanes were restarted at once, then came up later); lanes 9-10 waited on that,
their dirs were only created. No code change was needed: `wdlane` (wd2.py `LANE_MAX = 10`), `lanes.MAX_LANE = 10` and the
watchdog (from `~/ce_fleetlanes10`) already covered 10 lanes. **The live checkout's `install-fleet-lane.sh` still only
accepts 3..5** (main e85360f0 is not on the r18-live line), so render lane units from `~/ce_fleetlanes10`, as for 6-10.

| lane | LXC / bridge | adb | adb server | seed | container up | first switch |
|---|---|---|---|---|---|---|
| 9 | `wdlane9` 192.168.249.112 | 192.168.249.112:5555 | 5045 | nemo17 | 07:05 | 07:36 (waited for lane 3 to leave nemo17, then "nothing due") |
| 10 | `wdlane10` 192.168.250.112 | 192.168.250.112:5555 | 5046 | nemo9 | 08:04 | 08:07 |

Steps per lane: `/etc/ai-server-2/memguard.json` lanes lane9 26/22/32, lane10 28/24/34 GB + cg_caps 4G/5G (backup
`memguard.json.bak-1204-lanes910`, `systemctl restart as2-memguard`); `~/lanes5_1201/clone_lane.sh N`;
`sudo wdlane --instance laneN start` (19.32.4, boot_completed in < 60 s); `bash ~/ce_fleetlanes10/clashllm/systemd/install-fleet-lane.sh N`;
`lanes rebalance lane1 .. laneN` (10 lanes = 5 accounts each); `systemctl --user start clashllm-fleet-laneN`.
Monitor: root transient unit `lanes10-mon` -> `~/lanes10_1204/mon.jsonl` (lanes 1-10); `chk.py START` / `m.py START END`
there summarise it and picks.jsonl.

**Evidence (07:36-08:38):** system_server unchanged on all ten lanes, no watchdog trip, no memguard LANE/SHED line, no
start.blocked; binder_linux lines only each lane's own boot plus the usual "process died" groups. MemAvailable min 57.9 GB
(median 73.6), load 15-19 on 32 threads, CPU PSI some avg300 3.6. iGPU VRAM 13.4 GB (8 lanes) -> 14.7 GB (10) of the 16 GB
carve-out: the game takes ~1.4 GB and surfaceflinger ~0.12 GB per lane, so this is the next limit for lanes > 10.
Per new lane: container 1.7-2.5 GB, daemon 0.1-0.5 GB median (peaks 4.5 GB in planner search). Lanes 9 and 10 did real
slots: switches, opening/collect, builder starts, research; one lane-9 farm top-off on nemo1 failed on "not enough elixir"
to train (account state, same failure on other lanes before), no farm attack done on 9/10 in the window.

| | 8 lanes 05:04-07:04 / 06:04-07:04 | 10 lanes 08:07-08:38 |
|---|---|---|
| slots/h (picks slot_done) | 103.5 / 113.0 | 96.6 (9+10 lanes 07:36-08:38: 104.4) |
| verified switches/h | 97.5 / 105.0 | 79.2 |
| switch fails | 1.0 % / 0.9 % | 0 (lane 7: 2 "no village" device faults 07:4x, pre-existing kind) |
| builder wake lateness p90 / mean / > 10 min (fleetrate) | 591 s / 189 s / 10 % (2 h) | 106 s / 36 s / 2 % (0.55 h) |
| builder-busy (utilisation 1 h) | 79.3 % | 84.4 % |

The fleet is demand-bound at 50 accounts: lanes 9/10 spent most of the window in "wait: nothing due" (4.4 lane-h busy per
hour over 10 lanes), so slots/h did not rise; the gain is lateness (builders are visited sooner). Short window with two
fleet-utilisation RELOADs (08:16 3e9bdf3c) in it: re-read `utilisation --hours 6` later.
**Undo one lane (N = 9, 10):** `touch ~/clashllm-data/fleet/lanes/laneN/daemon.STOP; systemctl --user stop clashllm-fleet-laneN;
sudo /usr/local/sbin/wdlane --instance laneN stop; ~/clashllm-venv/bin/python -m clashllm.fleet.lanes rebalance lane1 .. lane(N-1)`
(then `rm ~/clashllm-data/fleet/lanes/laneN/daemon.STOP` before a restart). Stop the monitor: `sudo systemctl stop lanes10-mon`.
