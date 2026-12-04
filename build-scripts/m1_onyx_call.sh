#!/usr/bin/env bash
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
ALICE="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
PKGP="gno.land/r/$ALICE/m1/counter/v0"
PW="dev-only-testnet"

echo "=== full render (before) ==="
gnokey query "vm/qrender" -remote "$RPC" -data "$PKGP:" 2>&1 | head -8

echo "=== 1. SIMULATE ONLY: Increment (discipline #6) ==="
SIM=$(printf '%s\n' "$PW" | gnokey maketx call \
  -pkgpath "$PKGP" -func Increment \
  -gas-fee 3000000ugnot -gas-wanted 20000000 \
  -simulate only \
  -chainid onyx-1 -remote "$RPC" \
  -insecure-password-stdin alice 2>&1)
grep -E "OK!|GAS USED|Error|Data:" <<<"$SIM" | head -5
SUG=$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\)?: [0-9]+|with 5% margin: [0-9]+' <<<"$SIM" | grep -oE '[0-9]+$' | head -1)
GW=${SUG:-20000000}
GW=$(( GW + GW / 10 ))
echo "gas-wanted to use (suggested +10%): $GW"

echo "=== 2. REAL Increment tx ==="
printf '%s\n' "$PW" | gnokey maketx call \
  -pkgpath "$PKGP" -func Increment \
  -gas-fee 3000000ugnot -gas-wanted "$GW" \
  -chainid onyx-1 -remote "$RPC" \
  -insecure-password-stdin alice 2>&1 | grep -E "OK!|HEIGHT|TX HASH|GAS USED|Error|Data:" | head -8

echo "=== 3. render (after) ==="
gnokey query "vm/qrender" -remote "$RPC" -data "$PKGP:" 2>&1 | head -8

echo "=== 4. alice balance ==="
gnokey query bank/balances/$ALICE -remote "$RPC"
echo "M1_ONYX_CALL_DONE"
