#!/usr/bin/env bash
# O24: deploy oracle/v1 + demo/v1 to Onyx (v0 trio NEVER touched — public
# realms are immutable; the v1 paths are new so no PkgExistError possible).
# Waste-safe against the flaky RPC:
#   - stability probe before anything signed
#   - simulate WITH RETRY; a simulate that fails on network never broadcasts
#   - after a failed/ambiguous broadcast, existence is checked BEFORE any retry
#   - success rule: literal "OK!" (exit codes not trusted, §13)
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
ORACLE1="gno.land/r/$NS/waag/oracle/v1"
DEMO1="gno.land/r/$NS/waag/demo/v1"
KU=g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
KR=g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
CG=g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw

fee_for_gw() { echo $(( $1 * 125 / 100000 )); }
step() { echo ""; echo "================ $* ================"; date '+%F %T %z'; }

_run_signed() {
  local attempt out
  for attempt in 1 2 3 4 5 6; do
    out="$(printf '%s\n' "$PW" | "$@" 2>&1 || true)"
    if ! grep -q "resource temporarily unavailable" <<<"$out"; then
      printf '%s\n' "$out"; return 0
    fi
    echo "   (keybase DB busy; retry $attempt in 3s)" >&2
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

exists_on_chain() { # pkgpath marker -> 0 if the realm renders with its header
  gnokey query "vm/qrender" -remote "$RPC" -data "$1:" 2>&1 | grep -qF "$2"
}
ORACLE_MARK="GNOT/USD price feed"
DEMO_MARK="demo vault (MOCK)"

step "0. RPC stability probe (3 consecutive good queries)"
GOOD=0
for i in $(seq 1 12); do
  if gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | grep -q "data:"; then
    GOOD=$((GOOD+1)); [ "$GOOD" = 3 ] && { echo "RPC STABLE after $i probe(s)"; break; }
  else
    GOOD=0; echo "   probe $i failed; 3s"; sleep 3
  fi
  sleep 1
done
[ "$GOOD" = 3 ] || { echo "FATAL: RPC not stable — aborting before any spend"; exit 1; }

deploy_v1() { # pkgpath pkgdir marker
  local pkg="$1" dir="$2" mark="$3" simout suggested gw fee out attempt
  step "deploy $pkg"
  if exists_on_chain "$pkg" "$mark"; then echo "ALREADY ON CHAIN (unexpected!) — aborting"; exit 1; fi
  for attempt in 1 2 3; do
    simout="$(_run_signed gnokey maketx addpkg -pkgpath "$pkg" -pkgdir "$dir" \
      -gas-fee "$(fee_for_gw 132000000)ugnot" -gas-wanted 132000000 \
      -simulate only -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin alice)"
    suggested="$(_suggested "$simout")"
    [ -n "$suggested" ] && break
    echo "   simulate attempt $attempt failed (network?); 5s"; sleep 5
  done
  if [ -z "${suggested:-}" ]; then echo "FATAL: simulate never succeeded — NOT broadcasting"; printf '%s\n' "$simout" | tail -8; exit 1; fi
  grep -E "GAS USED|STORAGE DELTA|STORAGE FEE|TOTAL TX COST" <<<"$simout" | sed 's/^/   sim: /'
  gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
  echo "   -> broadcast gw $gw fee ${fee}ugnot"
  out="$(_run_signed gnokey maketx addpkg -pkgpath "$pkg" -pkgdir "$dir" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin alice)"
  if grep -q "OK!" <<<"$out"; then
    grep -E "OK!|HEIGHT|TX HASH|STORAGE" <<<"$out" | sed 's/^/   tx: /'
  else
    echo "   broadcast output lacks OK! — checking chain before any retry"
    printf '%s\n' "$out" | tail -8
    sleep 8
    if exists_on_chain "$pkg" "$mark"; then echo "   tx WAS included despite output — treating as success"
    else echo "FATAL: $pkg not on chain; STOPPING for manual review (no blind retry)"; exit 1; fi
  fi
}

deploy_v1 "$ORACLE1" "$REPO/contracts/r/oracle/v1" "$ORACLE_MARK"
deploy_v1 "$DEMO1"   "$REPO/contracts/r/demo/v1"   "$DEMO_MARK"

call_tx() { # key pkg func args... (simulate-first, §0.1 discipline #6)
  local key="$1" pkg="$2" fn="$3"; shift 3
  local args=() a simout suggested gw fee out
  for a in "$@"; do args+=(-args "$a"); done
  simout="$(_run_signed gnokey maketx call -pkgpath "$pkg" -func "$fn" "${args[@]}" \
    -gas-fee 25000ugnot -gas-wanted 20000000 -simulate only \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  suggested="$(_suggested "$simout")"
  if [ -z "$suggested" ]; then echo "!! SIMULATE FAILED for $fn:"; printf '%s\n' "$simout" | tail -6; exit 1; fi
  gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
  echo "   sim: $(grep -E 'GAS USED' <<<"$simout" | head -1 | sed 's/^ *//')  -> gw $gw fee ${fee}ugnot"
  out="$(_run_signed gnokey maketx call -pkgpath "$pkg" -func "$fn" "${args[@]}" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  if grep -q "OK!" <<<"$out"; then
    grep -E "HEIGHT|TX HASH" <<<"$out" | sed 's/^/   /'
  else
    echo "!! TX FAILED for $fn:"; printf '%s\n' "$out" | tail -10; exit 1
  fi
}

step "register the three sources on oracle/v1 (alice)"
call_tx alice "$ORACLE1" RegisterSource kucoin GNOT "$KU"
call_tx alice "$ORACLE1" RegisterSource kraken GNOT "$KR"
call_tx alice "$ORACLE1" RegisterSource coingecko GNOT "$CG"

step "verify oracle/v1 render"
gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE1:" 2>&1 | head -14
step "verify demo/v1 render (empty vault, feed not answering yet)"
gnokey query "vm/qrender" -remote "$RPC" -data "$DEMO1:" 2>&1 | head -10

step "balances after deploy"
for k in "$NS" "$KU" "$KR" "$CG"; do
  printf '%s -> ' "$k"
  gnokey query "bank/balances/$k" -remote "$RPC" 2>&1 | grep -E "data:" || true
done
echo ""
echo "V1_ONYX_DEPLOY_DONE"
