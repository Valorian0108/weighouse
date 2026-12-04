#!/usr/bin/env bash
# M8.6 Phase B: ONE real feeder cycle to unfreeze the oracle (owner-approved
# in chat 2026-12-03, "cycl"). Exact M7.4 pattern: build, dry run first
# (-simulate only), then one broadcast cycle with the M5-proven gas flags
# (gw 7,856,029 / fee 9,820 ugnot per SubmitPrice). Receipt:
# gfeed-runs/m8_6_unfreeze.log
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GFEED_PASSWORD="dev-only-testnet"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PKG="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1"
BOT="/mnt/c/Users/USER/computing  logic/gfeed/bot"
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m8_6_unfreeze.log"
GW="7856029"; FEE="9820ugnot"

{
echo "=== M8.6 unfreeze cycle: $(date '+%F %T %z') ==="
echo "== build feeder =="
(cd "$BOT" && go build -o /tmp/feeder86 ./cmd/feeder) && echo "build OK" || { echo "!! BUILD FAILED"; exit 1; }

echo; echo "== dry run first (-simulate only, never broadcasts) =="
/tmp/feeder86 -once -simulate only -remote "$RPC" -chainid "$CHAINID" -pkgpath "$PKG" \
  -gas-wanted "$GW" -gas-fee "$FEE" -retries 1 -quorum 2 2>&1 | tail -4

echo; echo "== REAL cycle: one broadcast per source =="
/tmp/feeder86 -once -remote "$RPC" -chainid "$CHAINID" -pkgpath "$PKG" \
  -gas-wanted "$GW" -gas-fee "$FEE" -retries 1 -quorum 2 2>&1 | tail -4

echo; echo "== wait 2 blocks (~15s) for the median to publish =="
sleep 15

echo; echo "== oracle v1 dashboard after the cycle =="
gnokey query "vm/qrender" -remote "$RPC" -data "$PKG:" 2>&1 | head -16

echo; echo "== bank dashboard: expect ANSWERING =="
gnokey query "vm/qrender" -remote "$RPC" \
  -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1:" 2>&1 | head -14
} 2>&1 | tee -a "$LOG"
echo "UNFREEZE_DONE"
