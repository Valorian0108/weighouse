#!/usr/bin/env bash
# Step 10 debug: simulate RepayWithGNOT (send-only) and print the FULL output
# including the panic trace, to locate the cdpmath collateral-floor refusal.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"; CHAINID="onyx-1"
PW="${GNOKEY_PW:-dev-only-testnet}"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
BANK="gno.land/r/$NS/waag/bank/v2"
printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$BANK" -func RepayWithGNOT \
  -send 100000ugnot -gas-wanted 20000000 -gas-fee 25000ugnot \
  -simulate only -chainid "$CHAINID" -remote "$RPC" \
  -insecure-password-stdin demo-bob 2>&1
echo REPAYGNOT_SIM_DONE
