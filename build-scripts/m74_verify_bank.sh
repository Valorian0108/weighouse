#!/usr/bin/env bash
# Verify the bank is live on Onyx: retry qrender up to 4 times, 20s apart
# (Onyx RPC is load-balanced across nodes; a stale node can lag seconds
# behind, seen live on 2026-12-01 right after the deploy txs).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
exec > >(tee -a "$RUNS/m74_onyx_deploy.log") 2>&1

echo
echo "=== post-deploy verification retries: $(date '+%F %T %z') ==="
for i in 1 2 3 4; do
  echo "-- attempt $i: $(date '+%T %z')"
  out=$(gnokey query "vm/qrender" -data "gno.land/r/$NS/waag/bank/v1:" -remote "$RPC" 2>&1)
  if grep -q "The Waag - bank" <<<"$out"; then
    echo "BANK LIVE ON ONYX. Dashboard:"
    printf '%s\n' "$out" | head -45
    echo BANK_VERIFIED
    exit 0
  fi
  printf '%s\n' "$out" | head -4
  sleep 20
done
echo BANK_NOT_VISIBLE_YET
