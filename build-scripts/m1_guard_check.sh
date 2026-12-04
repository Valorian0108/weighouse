#!/usr/bin/env bash
# M1 bonus: prove the admin guard rejects a real tx from a non-admin key
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="http://127.0.0.1:26657"
ALICE="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
PKGP="gno.land/r/$ALICE/m1/counter/v0"
PW="dev-only-testnet"

echo "=== SetCount(999) signed by feeder-kucoin (NOT admin) — must FAIL ==="
printf '%s\n' "$PW" | gnokey maketx call \
  -pkgpath "$PKGP" -func SetCount -args 999 \
  -gas-fee 100000ugnot -gas-wanted 2000000 \
  -chainid dev -remote "$RPC" \
  -insecure-password-stdin feeder-kucoin 2>&1 | grep -E "OK!|Error|panic|admin|TX HASH" | head -8

echo "=== state must still show count 42 ==="
curl -s "http://127.0.0.1:8888/r/$ALICE/m1/counter/v0" | grep -oE "count:       [0-9]+" | head -1
echo "M1_GUARD_CHECK_DONE"
