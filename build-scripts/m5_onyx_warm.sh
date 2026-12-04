#!/usr/bin/env bash
# M5 step 4: warm cycle — ONE real broadcast cycle (-once) of the feeder
# against Onyx, all 3 sources. Gas flags from the measured SubmitPrice
# simulate (used 6,801,757; suggested 7,141,845):
#   gw = suggested x 1.10 = 7,856,029 ; fee = gw x 125/100000 = 9,820ugnot
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
BOT="/mnt/c/Users/USER/computing  logic/gfeed/bot"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v0"
RPC="https://rpc.onyx.testnets.gno.land:443"

echo "== build feeder (onyx binary) =="
cd "$BOT"
go build -o "$HOME/gfeed-feeder-onyx" ./cmd/feeder && echo "build OK"

echo "== guard check: feeder must REFUSE onyx without explicit -gas-fee =="
GFEED_PASSWORD=dev-only-testnet "$HOME/gfeed-feeder-onyx" -once \
  -remote "$RPC" -chainid onyx-1 -pkgpath "$ORACLE" 2>&1 | head -3

echo "== warm cycle: -once with explicit formula fees =="
GFEED_PASSWORD=dev-only-testnet "$HOME/gfeed-feeder-onyx" -once \
  -remote "$RPC" -chainid onyx-1 -pkgpath "$ORACLE" \
  -gas-wanted 7856029 -gas-fee 9820ugnot 2>&1 | tee "/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_warmcycle.log"

echo "== render after warm cycle =="
gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 | head -22
