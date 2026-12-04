#!/usr/bin/env bash
# m5_demo_deploy_onyx.sh — broadcast the demo realm to Onyx via deploy.sh.
# feedmath + oracle SKIP (already on chain, proven in the simulate pass);
# demo deploys with simulate-derived gas + formula fee. Receipt in gfeed-runs/.
set -euo pipefail
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
LOGF="/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_demo_deploy.log"
export GFEED_REPO="$REPO"
tr -d '\r' < "$REPO/scripts/deploy.sh" > /tmp/deploy_run.sh
{
  date '+== demo deploy started %F %T %z =='
  bash /tmp/deploy_run.sh onyx deploy
  date '+== demo deploy finished %F %T %z =='
} 2>&1 | tee "$LOGF"
