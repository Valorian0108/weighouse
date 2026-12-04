#!/usr/bin/env bash
# M5 step 3: RegisterSource x3 on Onyx (admin=alice).
# Discipline: simulate-only first per call, derive gw/fee from the chain's
# own suggestion (gw = suggested x 1.10, fee = gw x 125/100000), then broadcast.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v0"
PW="dev-only-testnet"
KU="g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0"
KR="g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh"
CG="g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw"

fee_for_gw() { echo $(( $1 * 125 / 100000 )); }

register() {
  local sid="$1" key="$2"
  echo "-- RegisterSource $sid"
  local simout
  simout=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$ORACLE" \
    -func RegisterSource -args "$sid" -args GNOT -args "$key" \
    -gas-wanted 20000000 -gas-fee 25000ugnot \
    -simulate only -chainid "$CHAINID" -remote "$RPC" \
    -insecure-password-stdin alice 2>&1 || true)
  local sug
  sug=$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)
  [ -z "$sug" ] && sug=$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)
  if [ -z "$sug" ]; then
    echo "   simulate gave no suggestion; output:"; printf '%s\n' "$simout" | tail -8; return 1
  fi
  local gw=$(( sug + sug * 10 / 100 ))
  local fee=$(fee_for_gw "$gw")
  echo "   sim suggested $sug -> gw $gw fee ${fee}ugnot"
  local out
  out=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$ORACLE" \
    -func RegisterSource -args "$sid" -args GNOT -args "$key" \
    -gas-wanted "$gw" -gas-fee "${fee}ugnot" \
    -chainid "$CHAINID" -remote "$RPC" \
    -insecure-password-stdin alice 2>&1 || true)
  printf '%s\n' "$out" | grep -E "OK!|HEIGHT|TX HASH|Error|Data:" | head -5
  if ! grep -q "OK!" <<<"$out"; then
    echo "   FULL OUTPUT:"; printf '%s\n' "$out" | tail -15; return 1
  fi
}

register kucoin   "$KU" || exit 1
register kraken   "$KR" || exit 1
register coingecko "$CG" || exit 1

echo; echo "== render after registration =="
gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 | head -20
