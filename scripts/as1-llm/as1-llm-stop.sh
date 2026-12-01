#!/bin/bash
export PATH=$HOME/.local/bin:$PATH
# ExecStopPost of as1-llm: unload Strata and give the labeller back its GPU (only if we parked it).
strata-mode off --force
if [ -e "$HOME/.local/state/as1-llm/we_made_stop" ]; then rm -f "$HOME/ClashRuns/arch19label/label/STOP_AS1" "$HOME/.local/state/as1-llm/we_made_stop"; fi
exit 0
