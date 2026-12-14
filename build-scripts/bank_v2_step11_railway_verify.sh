#!/usr/bin/env bash
# Local end-to-end verification of the Railway feeder package, WITHOUT Railway
# and WITHOUT spending: proves the exact things the container relies on.
#   1. rebuild both binaries STRIPPED static (what actually ships)
#   2. static gnokey can recover-import a key (throwaway, isolated home)
#   3. static gnokey talks to mainnet (read-only balance query)
#   4. static feeder + static gnokey integrate: one SIMULATE-ONLY cycle against
#      mainnet using the real keybase (no broadcast, no spend). PATH puts the
#      static gnokey first, mirroring /usr/local/bin in the image.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
ROOT=/mnt/c/Users/USER/weighhouse-mainnet
BIN="$ROOT/railway/bin"
mkdir -p "$BIN"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
RPC="https://rpc.gno.land:443"
REALHOME="$HOME/.config/gno"
PW="dev-only-testnet"
COINGECKO_ADDR="g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw"

echo "=== 1. rebuild STRIPPED static binaries (deps cached) ==="
( cd "$HOME/gno-src" && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
    go build -trimpath -ldflags="-s -w" -o "$BIN/gnokey" ./gno.land/cmd/gnokey ) 2>&1 | tail -4
( cd "$ROOT/gfeed/bot" && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
    go build -trimpath -ldflags="-s -w" -o "$BIN/feeder" ./cmd/feeder ) 2>&1 | tail -4
ls -la "$BIN/gnokey" "$BIN/feeder" 2>&1
echo "-- static check (expect 'not a dynamic executable'):"
ldd "$BIN/gnokey" 2>&1 | head -1
ldd "$BIN/feeder" 2>&1 | head -1

echo; echo "=== 2. static gnokey recover round-trip (THROWAWAY, isolated home) ==="
T1="$(mktemp -d)"; T2="$(mktemp -d)"; TPW="throwaway-pw"
CREATE_OUT="$(printf '%s\n%s\n' "$TPW" "$TPW" | "$BIN/gnokey" add -home "$T1" -insecure-password-stdin throwaway 2>&1)"
MNEM="$(printf '%s\n' "$CREATE_OUT" | grep -E '^[a-z]+( [a-z]+)+$' | head -1)"
ADDR="$(printf '%s\n' "$CREATE_OUT" | grep -oE 'g1[a-z0-9]{38}' | head -1)"
echo "created throwaway addr: $ADDR (mnemonic words: $(echo "$MNEM" | wc -w))"
printf '%s\n%s\n%s\n' "$MNEM" "$TPW" "$TPW" \
  | "$BIN/gnokey" add -home "$T2" -recover -force -insecure-password-stdin throwaway2 >/dev/null 2>&1
LIST_OUT="$(printf '%s\n' "$TPW" | "$BIN/gnokey" list -home "$T2" 2>&1)"
if grep -q "$ADDR" <<<"$LIST_OUT"; then
  echo "STATIC_RECOVER_OK: static gnokey recovered $ADDR"
else
  echo "STATIC_RECOVER_FAIL"; printf '%s\n' "$LIST_OUT" | head
fi
rm -rf "$T1" "$T2"

echo; echo "=== 3. static gnokey read-only mainnet query (network function) ==="
"$BIN/gnokey" query "bank/balances/$COINGECKO_ADDR" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1

echo; echo "=== 4. STATIC feeder + STATIC gnokey integration (SIMULATE-ONLY, no spend) ==="
PATH="$BIN:$PATH" GNOHOME="$REALHOME" GFEED_PASSWORD="$PW" \
  "$BIN/feeder" -remote "$RPC" -chainid "gnoland-1" -pkgpath "$ORACLE" \
  -gas-wanted 9000000 -gas-fee 11250ugnot -once -simulate only 2>&1 | tail -8
echo RAILWAY_VERIFY_DONE
