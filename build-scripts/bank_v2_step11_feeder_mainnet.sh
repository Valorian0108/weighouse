#!/usr/bin/env bash
# Step 11 feed keeping on MAINNET (gnoland-1): run the M4 feeder bot against the
# LIVE mainnet oracle/v1 with the REAL feeder keys.
#   mode sim  : one cycle, simulate only, never broadcasts (guard + gas probe)
#   mode once : one cycle, broadcasts (SPENDS REAL GNOT from the feeder keys)
#   mode loop : continuous heartbeat, -interval (default 300s), real GNOT
# Mainnet charges the gas-fee cap IN FULL (proven by the Step 11 deploy: alice's
# loss equalled the two caps exactly), so the fee is right-sized to
# gas-wanted * 125 / 100000 ugnot (1ugnot/1000gas x 1.25 margin), NOT the 3 GNOT
# local default. gas-wanted is sized from the sim probe. The password comes from
# the environment and never enters argv.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
MODE="${1:-sim}"
INTERVAL="${2:-300s}"
GW="${GW:-9000000}"                       # gas-wanted per SubmitPrice (sized from sim: real use ~7.2M)
RPC="https://rpc.gno.land:443"
CHAINID="gnoland-1"
PKG="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1"
LOG="/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs/bank_v2_step11_feeder_mainnet.log"
FEE=$(( GW * 125 / 100000 ))ugnot
cd /mnt/c/Users/USER/weighhouse-mainnet/gfeed/bot || exit 1
ARGS=(-remote "$RPC" -chainid "$CHAINID" -pkgpath "$PKG"
      -gas-wanted "$GW" -gas-fee "$FEE")
case "$MODE" in
  sim)  ARGS+=(-once -simulate only) ;;
  once) ARGS+=(-once) ;;
  loop) ARGS+=(-interval "$INTERVAL") ;;
  *)    echo "usage: $0 [sim|once|loop] [interval]"; exit 1 ;;
esac
{
echo "=== feeder $MODE on MAINNET: $(date '+%F %T %z') ==="
echo "rpc=$RPC chainid=$CHAINID gas-wanted=$GW gas-fee=$FEE"
GFEED_PASSWORD="${GNOKEY_PW:-dev-only-testnet}" go run ./cmd/feeder "${ARGS[@]}" 2>&1 | tail -30
echo "FEEDER_MAINNET_${MODE}_DONE"
} 2>&1 | tee -a "$LOG"
