#!/usr/bin/env bash
# M7.4 step 3: unfreeze the Onyx feed with ONE real feeder cycle against
# oracle v1, then verify the bank dashboard flips FROZEN -> ANSWERING.
# Gas flags from the measured M5 SubmitPrice simulate (used 6,801,757;
# gw = suggested x 1.10 = 7,856,029; fee = gw x 125/100000 = 9,820ugnot),
# the exact values proven live in m5_onyx_warm.sh / m5_onyx_warmcycle.log.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
BOT="/mnt/c/Users/USER/computing  logic/gfeed/bot"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
BANK="gno.land/r/$NS/waag/bank/v1"
RPC="https://rpc.onyx.testnets.gno.land:443"
exec > >(tee "$RUNS/m74_onyx_unfreeze.log") 2>&1

echo "=== M7.4 Onyx unfreeze cycle: $(date '+%F %T %z') ==="

echo "== build feeder =="
cd "$BOT" || exit 1
go build -o "$HOME/gfeed-feeder-onyx" ./cmd/feeder && echo "build OK"

echo; echo "== dry run first (-simulate only, never broadcasts) =="
GFEED_PASSWORD=dev-only-testnet "$HOME/gfeed-feeder-onyx" -once -simulate only \
  -remote "$RPC" -chainid onyx-1 -pkgpath "$ORACLE" \
  -gas-wanted 7856029 -gas-fee 9820ugnot 2>&1 | tail -12

echo; echo "== REAL cycle: 3 live prices, one broadcast per source =="
GFEED_PASSWORD=dev-only-testnet "$HOME/gfeed-feeder-onyx" -once \
  -remote "$RPC" -chainid onyx-1 -pkgpath "$ORACLE" \
  -gas-wanted 7856029 -gas-fee 9820ugnot 2>&1 | tail -20

echo; echo "== wait 2 blocks (~15s) for the median to publish =="
sleep 15

echo; echo "== oracle v1 dashboard after the cycle =="
gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 | head -16

echo; echo "== BANK dashboard: expect ANSWERING =="
gnokey query vm/qrender -remote "$RPC" -data "$BANK:" 2>&1 | head -30
echo UNFREEZE_SCRIPT_DONE
