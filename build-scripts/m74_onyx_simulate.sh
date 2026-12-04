#!/usr/bin/env bash
# M7.4 step 1: Onyx SIMULATE ONLY (dry run, never broadcasts).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
exec > >(tee "$RUNS/m74_onyx_simulate.log") 2>&1

echo "=== M7.4 Onyx simulate: $(date '+%F %T %z') ==="
bash "$REPO/scripts/deploy.sh" onyx simulate
echo SIMULATE_SCRIPT_DONE
