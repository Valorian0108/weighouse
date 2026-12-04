#!/usr/bin/env bash
# M5 step 1: Onyx simulate pass (never broadcasts) — proves the fee retune
# and captures real gas estimates for the waag packages.
set -u
export GFEED_REPO="/mnt/c/Users/USER/computing  logic/gfeed"
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_simulate.log"
cd "/mnt/c/Users/USER/computing  logic/gfeed"
tr -d '\r' < scripts/deploy.sh > /tmp/deploy_waag.sh
bash /tmp/deploy_waag.sh onyx simulate 2>&1 | tee "$LOG"
