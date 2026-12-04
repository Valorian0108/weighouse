#!/usr/bin/env bash
set -euo pipefail
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
LOGF="/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_demo_simulate.log"
export GFEED_REPO="$REPO"
# strip any CR that Windows editing may have introduced, then run from /tmp
tr -d '\r' < "$REPO/scripts/deploy.sh" > /tmp/deploy_sim.sh
{
  date '+== simulate started %F %T %z =='
  bash /tmp/deploy_sim.sh onyx simulate
  date '+== simulate finished %F %T %z =='
} 2>&1 | tee "$LOGF"
