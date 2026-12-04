#!/usr/bin/env bash
# O24: RegisterSource x3 on oracle/v1 with node-flake tolerance.
# The first attempt hit a node-side GetBlockNode panic ("unexpected node with
# location") seconds after the addpkg — one lagging node in the Onyx RPC pool.
# Guard: read the render source table before each attempt; only register the
# sources NOT already listed, so retries can never double-register (which
# would panic and burn a fee).
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE1="gno.land/r/$NS/waag/oracle/v1"
DEMO1="gno.land/r/$NS/waag/demo/v1"
KU=g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
KR=g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
CG=g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw
fee_for_gw() { echo $(( $1 * 125 / 100000 )); }

_run_signed() {
  local attempt out
  for attempt in 1 2 3 4 5 6; do
    out="$(printf '%s\n' "$PW" | "$@" 2>&1 || true)"
    grep -q "resource temporarily unavailable" <<<"$out" || { printf '%s\n' "$out"; return 0; }
    sleep 3
  done
  printf '%s\n' "$out"; return 1
}

_suggested() {
  local s
  s="$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$1" | grep -oE '[0-9]+$' || true)"
  if [ -z "$s" ]; then s="$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$1" | grep -oE '[0-9]+$' || true)"; fi
  echo "$s"
}

call_tx() { # key pkg func args...
  local key="$1" pkg="$2" fn="$3"; shift 3
  local args=() a simout suggested gw fee out
  for a in "$@"; do args+=(-args "$a"); done
  simout="$(_run_signed gnokey maketx call -pkgpath "$pkg" -func "$fn" "${args[@]}" \
    -gas-fee 25000ugnot -gas-wanted 20000000 -simulate only \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  suggested="$(_suggested "$simout")"
  if [ -z "$suggested" ]; then
    echo "   sim FAILED — raw tail:"; printf '%s\n' "$simout" | grep -vE '^\s*$' | tail -5
    return 1
  fi
  gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
  out="$(_run_signed gnokey maketx call -pkgpath "$pkg" -func "$fn" "${args[@]}" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  if grep -q "OK!" <<<"$out"; then
    grep -E "HEIGHT|TX HASH" <<<"$out" | sed 's/^/   /'; return 0
  fi
  echo "   tx FAILED:"; printf '%s\n' "$out" | grep -E "Data:|panic" | head -3; return 1
}

for round in 1 2 3 4 5 6; do
  echo "== round $round $(date '+%F %T %z') =="
  R="$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE1:" 2>&1)"
  MISSING=0
  grep -qF "| kucoin "    <<<"$R" || { echo "   registering kucoin";    call_tx alice "$ORACLE1" RegisterSource kucoin GNOT "$KU"    || true; MISSING=1; }
  grep -qF "| kraken "    <<<"$R" || { echo "   registering kraken";    call_tx alice "$ORACLE1" RegisterSource kraken GNOT "$KR"    || true; MISSING=1; }
  grep -qF "| coingecko " <<<"$R" || { echo "   registering coingecko"; call_tx alice "$ORACLE1" RegisterSource coingecko GNOT "$CG" || true; MISSING=1; }
  if [ "$MISSING" = 0 ]; then echo "ALL THREE SOURCES REGISTERED"; break; fi
  sleep 10
done

echo ""
echo "== final oracle/v1 render =="
gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE1:" 2>&1 | head -14
echo ""
echo "== demo/v1 render (must work now) =="
gnokey query "vm/qrender" -remote "$RPC" -data "$DEMO1:" 2>&1 | head -12
echo ""
echo "V1_REGISTER_DONE"
