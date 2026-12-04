#!/usr/bin/env bash
# M1 gnodev rehearsal: simulate -> deploy -> call -> render (all local, zero cost)
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"
ALICE="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
PKGD="/mnt/c/Users/USER/computing  logic/gfeed/contracts/r/m1/counter/v0"
PKGP="gno.land/r/$ALICE/m1/counter/v0"
PW="dev-only-testnet"

echo "=== 0. alice balance on local chain ==="
gnokey query bank/balances/$ALICE -remote "$RPC"

echo "=== 1. SIMULATE ONLY (dry run, discipline #6) ==="
printf '%s\n' "$PW" | gnokey maketx addpkg \
  -pkgpath "$PKGP" -pkgdir "$PKGD" \
  -gas-fee 1000000ugnot -gas-wanted 4000000 \
  -simulate only \
  -chainid dev -remote "$RPC" \
  -insecure-password-stdin alice 2>&1 | tail -15

echo "=== 2. REAL addpkg to local chain ==="
printf '%s\n' "$PW" | gnokey maketx addpkg \
  -pkgpath "$PKGP" -pkgdir "$PKGD" \
  -gas-fee 1000000ugnot -gas-wanted 4000000 \
  -chainid dev -remote "$RPC" \
  -insecure-password-stdin alice 2>&1 | tail -12

echo "=== 3. call Increment twice ==="
for i in 1 2; do
  printf '%s\n' "$PW" | gnokey maketx call \
    -pkgpath "$PKGP" -func Increment \
    -gas-fee 100000ugnot -gas-wanted 2000000 \
    -chainid dev -remote "$RPC" \
    -insecure-password-stdin alice 2>&1 | tail -6
done

echo "=== 4. call SetCount(42) as admin ==="
printf '%s\n' "$PW" | gnokey maketx call \
  -pkgpath "$PKGP" -func SetCount -args 42 \
  -gas-fee 100000ugnot -gas-wanted 2000000 \
  -chainid dev -remote "$RPC" \
  -insecure-password-stdin alice 2>&1 | tail -6

echo "=== 5. qrender ==="
curl -s "$RPC/vm/qrender?data=$PKGP:"
echo
echo "=== 6. alice balance after ==="
gnokey query bank/balances/$ALICE -remote "$RPC"
echo "M1_GNODEV_REHEARSAL_DONE"
