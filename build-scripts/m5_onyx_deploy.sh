#!/usr/bin/env bash
# M5 step 2: REAL Onyx deploy (broadcasts addpkg feedmath -> oracle).
# Owner approved 2026-11-27. Success rule: OK! + HEIGHT in output.
set -u
export GFEED_REPO="/mnt/c/Users/USER/computing  logic/gfeed"
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_deploy.log"
cd "$GFEED_REPO"
tr -d '\r' < scripts/deploy.sh > /tmp/deploy_waag_real.sh
bash /tmp/deploy_waag_real.sh onyx deploy 2>&1 | tee "$LOG"
