#!/bin/bash
# as1-llm: keep the Orca Flash-Next Strata LLM loaded on AI Server 1 (both 3090s) while this unit runs.
# Reuses the existing system unit strata.service (127.0.0.1:8081, gpurun --gpu 0,1) and strata-proxy (100.70.25.10:8080).
# Start: park the arch19 GPU labeller (STOP_AS1 file; it exits after the current base, GPU0 lease frees), wait for both
# cards, load Strata with a forever hold. Stop: unload, remove our STOP_AS1.
export PATH=$HOME/.local/bin:$PATH
STATE=$HOME/.local/state/as1-llm; mkdir -p "$STATE"
STOPF=$HOME/ClashRuns/arch19label/label/STOP_AS1
log() { echo "$(date '+%F %T') $*"; }
[ -e "$STOPF" ] || { touch "$STOPF"; touch "$STATE/we_made_stop"; log "parked arch19 labeller (STOP_AS1)"; }
for i in $(seq 1 60); do   # up to 10 min for the labeller chunk to finish
  s=$("$HOME/ClashEngineering/ops/aiserver/as1-linux/gpurun.sh" --status); echo "$s" | grep -q LEASED || break; sleep 10
done
log "cards: $(echo "$s" | tr '\n' ';')"
strata-mode on --hold forever || { log "strata-mode on failed"; exit 1; }
log "loaded"
while systemctl is-active -q strata.service; do sleep 15; done
log "strata.service ended"; exit 1
