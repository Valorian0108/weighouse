#!/usr/bin/env bash
# M7.4 step 2: Onyx REAL deploy (broadcasts). Simulate passed 14:11 today
# (receipt m74_onyx_simulate.log). Success rule: "OK!" in output, exit codes
# NOT trusted (§13).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
exec > >(tee -a "$RUNS/m74_onyx_deploy.log") 2>&1

echo
echo "=== M7.4 Onyx DEPLOY, attempt 2 (after RPC connection-reset wall at 14:13; guard added to deploy.sh: a network-failed simulate now aborts instead of broadcasting): $(date '+%F %T %z') ==="
bash "$REPO/scripts/deploy.sh" onyx deploy
echo DEPLOY_SCRIPT_DONE

echo; echo "== immediate verification: bank renders on Onyx =="
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
RPC="https://rpc.onyx.testnets.gno.land:443"
gnokey query "vm/qrender" -data "gno.land/r/$NS/waag/bank/v1:" -remote "$RPC" 2>&1 | head -40

echo; echo "== alice balance after deploy =="
gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | head -3
echo ONYX_DEPLOY_DONE
