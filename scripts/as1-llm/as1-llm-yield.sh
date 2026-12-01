#!/bin/bash
export PATH=$HOME/.local/bin:$PATH
# as1-llm-yield: AS1's LLM yields to ClasherAlpha work. Stops as1-llm when as1util HOLD is non-empty (HOLD=ALL), any
# *-served / gen2r*-* / R2 learner / trainer unit (or gen12 served/learner/W3) is active, or MemAvailable < 15 GB (after a
# 4 min load grace). Restarts it after 2 min of quiet (only if WE stopped it). Disable: systemctl --user disable --now as1-llm-yield
HOLDF=$HOME/ClashRuns/as1util/HOLD; MIN_GB=15; QUIET_S=120; GRACE_S=240
STATE=$HOME/.local/state/as1-llm; mkdir -p "$STATE"; MARK=$STATE/yielded
log() { echo "$(date '+%F %T') $*"; }
reason() {
  h=$(tr -d ' \n\r\t' < "$HOLDF" 2>/dev/null); [ -n "$h" ] && { echo "as1util HOLD=$h"; return 0; }
  u=$(systemctl --user list-units --no-legend --state=active,activating 2>/dev/null | awk '{print $1}' \
      | grep -E '(^|-)served|^gen2r[0-9]*-|(^|-)learner|gen12.*(served|trainer|learner)|W3|(^|-)R2' | grep -v -E '^as1-llm' | head -1)
  [ -n "$u" ] && { echo "unit $u"; return 0; }
  return 1; }
avail() { awk '/MemAvailable/ {printf "%d", $2/1048576}' /proc/meminfo; }
quiet_since=0; up_since=0
while :; do
  act=0; systemctl --user is-active -q as1-llm && act=1
  if r=$(reason); then
    quiet_since=0
    if [ $act = 1 ]; then log "yield: $r -> stop as1-llm"; touch "$MARK"; systemctl --user stop as1-llm; fi
  elif [ $act = 1 ]; then
    [ $up_since = 0 ] && up_since=$(date +%s)
    if systemctl is-active -q strata.service && [ $(( $(date +%s) - up_since )) -gt $GRACE_S ] && [ "$(avail)" -lt $MIN_GB ]; then
      log "yield: MemAvailable $(avail) GB < $MIN_GB -> stop as1-llm"; touch "$MARK"; systemctl --user stop as1-llm
    fi
  else
    up_since=0
    if [ -e "$MARK" ]; then
      [ $quiet_since = 0 ] && quiet_since=$(date +%s)
      if [ $(( $(date +%s) - quiet_since )) -ge $QUIET_S ] && [ "$(avail)" -ge 20 ]; then
        log "quiet 2 min, MemAvailable $(avail) GB -> restart as1-llm"; rm -f "$MARK"; systemctl --user start --no-block as1-llm; quiet_since=0
      fi
    fi
  fi
  sleep 20
done
