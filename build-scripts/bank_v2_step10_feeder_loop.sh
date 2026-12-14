#!/usr/bin/env bash
# Step 10 feed keeping: run the M4 feeder bot against LIVE Onyx.
#   mode sim  : one cycle, simulate only, never broadcasts (guard probe)
#   mode once : one cycle, broadcasts (Railway cron uses this)
#   mode loop : continuous heartbeat, -interval (default 300s) until stopped
# Onyx fee discipline: gw 20000000, fee 25000ugnot (= gw*125/100000), passed
# explicitly so submit.ValidateOnyxFee sees a conscious choice. TESTNET KEYS
# ONLY; the password comes from the environment and never enters argv.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
MODE="${1:-sim}"
INTERVAL="${2:-300s}"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PKG="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1"
LOG="/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs/bank_v2_step10_feeder_loop.log"
cd /mnt/c/Users/USER/weighhouse-mainnet/gfeed/bot || exit 1
ARGS=(-remote "$RPC" -chainid "$CHAINID" -pkgpath "$PKG"
      -gas-wanted 20000000 -gas-fee 25000ugnot)
case "$MODE" in
  sim)  ARGS+=(-once -simulate only) ;;
  once) ARGS+=(-once) ;;
  loop) ARGS+=(-interval "$INTERVAL") ;;
  *)    echo "usage: $0 [sim|once|loop] [interval]"; exit 1 ;;
esac
{
echo "=== feeder $MODE on Onyx: $(date '+%F %T %z') ==="
GFEED_PASSWORD="${GNOKEY_PW:-dev-only-testnet}" go run ./cmd/feeder "${ARGS[@]}" 2>&1 | tail -30
echo "FEEDER_${MODE}_DONE"
} 2>&1 | tee -a "$LOG"
