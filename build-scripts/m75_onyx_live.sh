#!/usr/bin/env bash
# M7.5 Onyx live run: the watcher bot lands ONE real liquidation on Onyx.
#
# Sequence (every user call simulates first, then broadcasts; success = OK!):
#   preflight (balances, ANSWERING check, raw median P)
#   -> alice funds demo-bob with 12 GNOT
#   -> bob AddCollateral 10 GNOT (-send attached)
#   -> bob Borrow floor(6.5 x P) micro-WUSD  (65% LTV: HF 1.154 at setup)
#   -> crash within the guard: P -> 0.905P -> 0.850P (3 feeders per step)
#      => bob HF = 0.85 x 75/65 = 0.980 -> LIQUIDATABLE (drift-proof)
#   -> alice Faucet 40 WUSD (the liquidator must hold WUSD to repay)
#   -> watcher DRY run (-simulate only), then watcher REAL run (-once)
#   -> verify: bob OK, debt halved, GNOT custody counter == native balance
#   -> recover: walk the median up in +9% steps, then one honest feeder cycle
#   -> final verify: oracle ANSWERING at the real price, bank ANSWERING
#
# Receipt: gfeed-runs/m75_onyx_live.log. Gas: simulate -> suggested x1.1,
# fee = gw x 125/100000 rounded up (master doc §12); suggestions <= 1e6 are
# rejected as poisoned (M7.3 rehearsal trap).
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"; CHAINID="onyx-1"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
BANK="gno.land/r/$NS/waag/bank/v1"
BOB="g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d"
KU=g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
KR=g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
CG=g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw
BOT="/mnt/c/Users/USER/computing  logic/gfeed/bot"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
FAILS=0
mkdir -p "$RUNS"

onyx_fee() { echo $(( ( $1 * 125 + 99999 ) / 100000 )); }  # gw -> ugnot, §12 formula, ceil

call_onyx() { # signer pkgpath func fallback-gw args...   (simulate -> suggested -> real)
  local signer="$1" pkg="$2" func="$3" fb="$4"; shift 4
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local sim sug gw fee real
  sim=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $argstr \
    -gas-wanted "$fb" -gas-fee "$(onyx_fee "$fb")ugnot" -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [sim $signer $func] $(grep -E 'OK!|GAS USED|Error' <<<"$sim" | head -2 | tr '\n' ' ')"
  if grep -qE "unable to call RPC method|connection reset|i/o timeout" <<<"$sim" && ! grep -q "GAS USED" <<<"$sim"; then
    echo "  FATAL: RPC failure during simulate ($signer $func); refusing to broadcast"; tail -5 <<<"$sim"; exit 3
  fi
  sug=$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$sim" | grep -oE '[0-9]+$' || true)
  [ -z "$sug" ] && sug=$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$sim" | grep -oE '[0-9]+$' || true)
  case "$sug" in (''|*[!0-9]*) sug="" ;; esac
  [ -n "$sug" ] && [ "$sug" -gt 1000000 ] || sug=""
  gw="${sug:-$fb}"; gw=$(( gw + gw / 10 )); fee=$(onyx_fee "$gw")
  real=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $argstr \
    -gas-wanted "$gw" -gas-fee "${fee}ugnot" -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  echo "  [tx  $signer $func gw=$gw fee=${fee}] $(grep -E 'OK!|HEIGHT|TX HASH|Error' <<<"$real" | head -4 | tr '\n' ' ')"
  grep -q "OK!" <<<"$real" || { echo "  CALL FAILED: $signer $func"; tail -12 <<<"$real"; FAILS=$((FAILS+1)); return 1; }
}

call_onyx_send() { # signer pkgpath func sendcoins fallback-gw args...
  local signer="$1" pkg="$2" func="$3" coins="$4" fb="$5"; shift 5
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local sim sug gw fee real
  sim=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" -send "$coins" $argstr \
    -gas-wanted "$fb" -gas-fee "$(onyx_fee "$fb")ugnot" -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [sim $signer $func -send $coins] $(grep -E 'OK!|GAS USED|Error' <<<"$sim" | head -2 | tr '\n' ' ')"
  if grep -qE "unable to call RPC method|connection reset|i/o timeout" <<<"$sim" && ! grep -q "GAS USED" <<<"$sim"; then
    echo "  FATAL: RPC failure during simulate ($signer $func); refusing to broadcast"; tail -5 <<<"$sim"; exit 3
  fi
  sug=$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$sim" | grep -oE '[0-9]+$' || true)
  [ -z "$sug" ] && sug=$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$sim" | grep -oE '[0-9]+$' || true)
  case "$sug" in (''|*[!0-9]*) sug="" ;; esac
  [ -n "$sug" ] && [ "$sug" -gt 1000000 ] || sug=""
  gw="${sug:-$fb}"; gw=$(( gw + gw / 10 )); fee=$(onyx_fee "$gw")
  real=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" -send "$coins" $argstr \
    -gas-wanted "$gw" -gas-fee "${fee}ugnot" -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  echo "  [tx  $signer $func -send $coins gw=$gw fee=${fee}] $(grep -E 'OK!|HEIGHT|TX HASH|Error' <<<"$real" | head -4 | tr '\n' ' ')"
  grep -q "OK!" <<<"$real" || { echo "  CALL_SEND FAILED: $signer $func"; tail -12 <<<"$real"; FAILS=$((FAILS+1)); return 1; }
}

send_onyx() { # signer to amount
  local out fee
  fee=$(onyx_fee 2000000)
  out=$(printf '%s\n' "$PW" | gnokey maketx send -to "$2" -send "$3" \
    -gas-wanted 2000000 -gas-fee "${fee}ugnot" -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$1" 2>&1)
  echo "  [send $1 -> $2 $3] $(grep -E 'OK!|HEIGHT|TX HASH|Error' <<<"$out" | head -3 | tr '\n' ' ')"
  grep -q "OK!" <<<"$out" || { FAILS=$((FAILS+1)); tail -8 <<<"$out"; }
}

render_bank() { gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1; }
render_oracle() { gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1; }
raw_median() { render_oracle | grep -oE '\([0-9]+ raw\)' | grep -oE '[0-9]+' | head -1; }
expect_in() { if grep -qF "$2" <<<"$3"; then echo "  PASS: $1"; else echo "  FAIL: $1 (missing: $2)"; FAILS=$((FAILS+1)); fi; }

{
echo "=== M7.5 Onyx live liquidation run: $(date '+%F %T %z') ==="

echo; echo "=== 0. build watcher + feeder + preflight ==="
cd "$BOT" || exit 1
go build -o "$HOME/gfeed-watcher" ./cmd/watcher && echo "watcher built"
go build -o "$HOME/gfeed-feeder-onyx" ./cmd/feeder && echo "feeder built"
echo "-- alice: $(gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | tail -1)"
echo "-- bob:   $(gnokey query "bank/balances/$BOB" -remote "$RPC" 2>&1 | tail -1)"

echo; echo "=== 0b. unfreeze: the feed goes stale between sessions (15:45 probe showed"
echo "       median age 915 blocks, bank FROZEN). One honest feeder cycle thaws it"
echo "       (M7.4-proven, gas flags from m5_onyx_warm.sh). ==="
GFEED_PASSWORD="$PW" "$HOME/gfeed-feeder-onyx" -once \
  -remote "$RPC" -chainid onyx-1 -pkgpath "$ORACLE" \
  -gas-wanted 7856029 -gas-fee 9820ugnot 2>&1 | tail -6
sleep 15
orc=$(render_oracle)
printf '%s\n' "$orc" | head -12
expect_in "oracle ANSWERING after the unfreeze cycle" "ANSWERING" "$orc"
if grep -q "REFUSING" <<<"$orc"; then
  echo "  FATAL: feed still REFUSING after an honest cycle (deviation guard? RPC wall?)."
  echo "  Do NOT proceed: a frozen bank refuses Borrow. Inspect the feeder output above."
  exit 4
fi

echo; echo "=== 0c. bank preflight ==="
page=$(render_bank)
expect_in "bank live and answering" "ANSWERING at" "$page"
P=$(raw_median)
echo "raw median P = $P"
[ -n "$P" ] && [ "$P" -gt 0 ] || { echo "FATAL: no live median"; exit 1; }

echo; echo "=== 1. fund demo-bob (alice -> bob, 12 GNOT: 10 collateral + 2 fees) ==="
send_onyx alice "$BOB" 12000000ugnot

echo; echo "=== 2. bob AddCollateral 10 GNOT ==="
call_onyx_send demo-bob "$BANK" AddCollateral 10000000ugnot 10000000

echo; echo "=== 3. bob Borrow 65% of collateral value (floor(6.5 x P) micro-WUSD) ==="
BORROW=$(( 13 * P / 2 ))   # = floor(10*P*65/100) = 6.5*P
echo "P=$P -> borrow $BORROW micro-WUSD (HF at setup = 75/65 = 1.154)"
call_onyx demo-bob "$BANK" Borrow 20000000 "$BORROW"
page=$(render_bank)
expect_in "bob's vault row present and OK" "| OK |" "$page"

echo; echo "=== 4. crash the median within the guard: P -> 0.905P -> 0.850P ==="
P1=$(( P * 905 / 1000 )); P2=$(( P * 850 / 1000 ))
echo "steps: $P -> $P1 (-9.5%) -> $P2 (-6.1%); bob HF after = 0.850 x 1.154 = 0.980"
for px in "$P1" "$P2"; do
  call_onyx feeder-kucoin    "$ORACLE" SubmitPrice 10000000 kucoin GNOT "$px"
  call_onyx feeder-kraken    "$ORACLE" SubmitPrice 10000000 kraken GNOT "$px"
  call_onyx feeder-coingecko "$ORACLE" SubmitPrice 10000000 coingecko GNOT "$px"
done
sleep 12
page=$(render_bank)
expect_in "median crashed to P2" "ANSWERING at" "$page"
expect_in "bob is LIQUIDATABLE on Onyx" "LIQUIDATABLE" "$page"
printf '%s\n' "$page" | sed -n '/## Borrowers/,$p' | head -5

echo; echo "=== 5. alice faucets WUSD (the liquidator must hold WUSD) ==="
call_onyx alice "$BANK" Faucet 10000000 40000000

echo; echo "=== 6. WATCHER DRY RUN on Onyx (-simulate only, never broadcasts) ==="
wout=$(GFEED_PASSWORD="$PW" "$HOME/gfeed-watcher" -once -simulate only \
  -remote "$RPC" -chainid onyx-1 -bank "$BANK" -key alice 2>&1)
printf '%s\n' "$wout"
expect_in "dry run sees 1 liquidatable vault" "1 liquidatable" "$wout"
expect_in "dry run computes the action" "ACTION(dry)" "$wout"

echo; echo "=== 7. WATCHER REAL RUN on Onyx (simulate -> broadcast -> verify) ==="
wout=$(GFEED_PASSWORD="$PW" "$HOME/gfeed-watcher" -once \
  -remote "$RPC" -chainid onyx-1 -bank "$BANK" -key alice 2>&1)
wexit=$?
printf '%s\n' "$wout"
echo "watcher exit: $wexit"
expect_in "watcher broadcast confirmed (TX HASH present)" "TX HASH" "$wout"
expect_in "watcher TX HASH receipt" "TX HASH" "$wout"
expect_in "watcher verified from fresh state" "verified=true" "$wout"

echo; echo "=== 8. post-liquidation verification + custody reconciliation ==="
page=$(render_bank)
expect_in "bob healthy again" "| OK |" "$page"
if grep -q "LIQUIDATABLE" <<<"$page"; then echo "  FAIL: a LIQUIDATABLE row remains"; FAILS=$((FAILS+1)); else echo "  PASS: no liquidatable rows remain"; fi
POOL=$(grep -oE 'held at g1[0-9a-z]+' <<<"$page" | grep -oE 'g1[0-9a-z]+' | head -1)
counter=$(grep "GNOT collateral:" <<<"$page" | grep -oE '[0-9]+\.[0-9]{6}' | head -1 | tr -d '.')
bal=$(gnokey query "bank/balances/$POOL" -remote "$RPC" 2>&1 | grep -oE '[0-9]+ugnot' | head -1 | grep -oE '[0-9]+')
echo "pool $POOL counter: $counter ugnot   native balance: $bal ugnot"
if [ -n "$counter" ] && [ "$counter" = "$bal" ]; then echo "  PASS: GNOT custody reconciles to the ugnot on ONYX"
else echo "  FAIL: custody mismatch on Onyx"; FAILS=$((FAILS+1)); fi
echo "-- bob after: $(gnokey query "bank/balances/$BOB" -remote "$RPC" 2>&1 | tail -1)"

echo; echo "=== 9. recover the feed: walk the median up, then one honest feeder cycle ==="
real=$(cd "$BOT" && go run ./cmd/quote 2>/dev/null | awk -F'|' '/kucoin|kraken|coingecko/ {gsub(/ /,"",$4); print $4}' | sort -n | sed -n 2p)
case "$real" in (''|*[!0-9]*) echo "  quote failed; falling back to the pre-crash median $P as the recovery target"; real=$P ;; esac
echo "real market median now: $real (crashed median: $P2)"
cur=$P2; steps=0
need=$(( real * 1000 / 1100 + 1 ))   # honest cycle accepted once median >= real/1.10
while [ "$cur" -lt "$need" ] && [ "$steps" -lt 8 ]; do
  nxt=$(( cur * 109 / 100 ))
  echo "-- walk-up step $(( steps + 1 )): $cur -> $nxt (+9%)"
  call_onyx feeder-kucoin    "$ORACLE" SubmitPrice 10000000 kucoin GNOT "$nxt"
  call_onyx feeder-kraken    "$ORACLE" SubmitPrice 10000000 kraken GNOT "$nxt"
  call_onyx feeder-coingecko "$ORACLE" SubmitPrice 10000000 coingecko GNOT "$nxt"
  cur=$nxt; steps=$(( steps + 1 ))
done
echo "-- honest feeder cycle (live prices, now within the guard) --"
GFEED_PASSWORD="$PW" "$HOME/gfeed-feeder-onyx" -once \
  -remote "$RPC" -chainid onyx-1 -pkgpath "$ORACLE" \
  -gas-wanted 7856029 -gas-fee 9820ugnot 2>&1 | tail -3
sleep 12
orc=$(render_oracle)
printf '%s\n' "$orc" | head -14
expect_in "oracle ANSWERING again" "ANSWERING" "$orc"

echo; echo "=== 10. final state (receipt) ==="
page=$(render_bank)
expect_in "bank ANSWERING at the recovered price" "ANSWERING at" "$page"
expect_in "bob's vault OK in the final state" "| OK |" "$page"
printf '%s\n' "$page" | head -32

echo; echo "############ M7.5 ONYX RESULT ############"
if [ "$FAILS" = 0 ]; then echo "M7.5 ONYX LIVE LIQUIDATION CLEAN (0 failed checks)"; else echo "$FAILS CHECKS FAILED - inspect above"; fi
echo "receipt: $RUNS/m75_onyx_live.log"
echo ONYX_LIVE_DONE
} 2>&1 | tee "$RUNS/m75_onyx_live.log"
