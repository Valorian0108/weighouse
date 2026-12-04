#!/usr/bin/env bash
# M7.5 gnodev rehearsal: the WATCHER BOT lands the liquidation.
#
# Same proven scenario as the M7.3 rehearsal runs 5-6 (fresh gnodev ->
# deploy.sh -> lendmath -> sources -> honest 45000 -> bank -> bob's full
# flow -> crash to 40000 -> bob LIQUIDATABLE), but step 10 no longer calls
# Liquidate by hand: it builds ./cmd/watcher and lets the bot find the
# liquidatable vault on the dashboard, simulate, broadcast, and verify.
# Step 12 then proves the watcher's frozen-feed behavior (it must report
# FROZEN and broadcast nothing).
#
# Receipt: gfeed-runs/m75_watcher_gnodev.log. Success rule per §13: "OK!"
# in output; exit codes not trusted.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
LENDMATH="gno.land/p/$NS/waag/lendmath/v0"
BANK="gno.land/r/$NS/waag/bank/v1"
KU=g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
KR=g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
CG=g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw
GW=30000000; GF=3000000ugnot
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
FAILS=0
mkdir -p "$RUNS"

{
trap 'pkill -f "gnodev local" 2>/dev/null' EXIT
echo "=== M7.5 watcher gnodev rehearsal: $(date '+%F %T %z') ==="

echo; echo "=== 0. repo state ==="
cd "$REPO" || exit 1
git log --oneline -1
echo "dirty files: $(git status --porcelain | wc -l)"

echo; echo "=== 1. build the watcher binary ==="
cd "$REPO/bot" || exit 1
go build -o "$HOME/gfeed-watcher" ./cmd/watcher || { echo "FATAL: watcher build failed"; exit 1; }
echo "watcher built: $HOME/gfeed-watcher"

echo; echo "=== 2. start gnodev detached (fresh chain), persistent log ==="
pkill -f "gnodev local" 2>/dev/null; sleep 1
cd "$HOME" || exit 1
nohup gnodev local -no-watch > "$RUNS/m75_watcher_gnodev.log" 2>&1 &
echo $! > "$RUNS/m75_watcher_gnodev.pid"
echo "gnodev pid $(cat "$RUNS/m75_watcher_gnodev.pid")"

echo; echo "=== 3. readiness probe (FUNCTIONAL: a real balance query must succeed) ==="
ready=0
for i in $(seq 1 120); do
  out=$(gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1)
  if ! printf '%s' "$out" | grep -qE "502|connection refused|proxy error|i/o timeout"; then
    ready=1; echo "node truly ready after ~${i}s"; break
  fi
  sleep 1
done
[ "$ready" = 1 ] || { echo "FATAL: node never became ready"; tail -20 "$RUNS/m75_watcher_gnodev.log"; exit 1; }

echo; echo "=== 4. deploy.sh local deploy (feedmath, oracle v0/v1, demo v0/v1) ==="
D="$REPO/scripts/deploy.sh"
sed -i 's/\r$//' "$D"
dep=$(bash "$D" local deploy 2>&1)
printf '%s\n' "$dep" | grep -E "SKIP|DEPLOY|OK!|HEIGHT|Error" | head -20
printf '%s\n' "$dep" | grep -q "deploy.sh done" || { echo "FATAL: deploy.sh failed"; printf '%s\n' "$dep" | tail -20; exit 1; }

addpkg_one() { # pkgpath pkgdir fallback-gw
  local pp="$1" pd="$2" fb="$3" simout sug gw out fee
  fee=$(( fb / 40 ))
  echo "-- [1/2] simulate addpkg: $pp"
  simout=$(printf '%s\n' "$PW" | gnokey maketx addpkg -pkgpath "$pp" -pkgdir "$pd" \
    -gas-fee "${fee}ugnot" -gas-wanted "$fb" -simulate only \
    -chainid $CHAINID -remote $RPC -insecure-password-stdin alice 2>&1)
  { grep -E "GAS USED|STORAGE|TOTAL TX COST|Error|already exists" <<<"$simout" | head -6 || echo "(no estimate lines)"; } | sed 's/^/   sim: /'
  sug=$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)
  [ -z "$sug" ] && sug=$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)
  case "$sug" in (''|*[!0-9]*) sug="" ;; esac
  [ -n "$sug" ] && [ "$sug" -gt 1000000 ] || sug=""
  gw="${sug:-$fb}"
  gw=$(( gw + gw / 10 ))
  fee=$(( gw / 40 ))
  echo "-- [2/2] DEPLOY $pp (gas-wanted $gw, fee ${fee}ugnot)"
  out=$(printf '%s\n' "$PW" | gnokey maketx addpkg -pkgpath "$pp" -pkgdir "$pd" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
    -chainid $CHAINID -remote $RPC -insecure-password-stdin alice 2>&1)
  grep -E "OK!|TX HASH|HEIGHT|Error|Data:" <<<"$out" | head -5 | sed 's/^/   tx: /'
  grep -q "OK!" <<<"$out" || { echo "FATAL: DEPLOY FAILED: $pp"; tail -15 <<<"$out"; exit 1; }
}

echo; echo "=== 5. verify deploy.sh landed lendmath + bank (bank FROZEN: no sources yet) ==="
# deploy.sh now carries lendmath AND bank in PKGS (M7.4), so it deploys the
# whole stack in dependency order. The bank's init() never touches the oracle
# (bank.gno:174-198: grc20.NewToken + seed mint + grc20reg.Register only), so
# it deploys cleanly against an empty oracle and renders FROZEN until sources
# register - exactly what the Onyx deploy did. We only VERIFY here; we do not
# re-addpkg (that would hit "package already exists").
chk=$(gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1 | head -16)
printf '%s\n' "$chk"
if grep -q "The Waag - bank" <<<"$chk"; then echo "  PASS: deploy.sh deployed the bank realm"
else echo "  FAIL: bank not deployed by deploy.sh"; FAILS=$((FAILS+1)); fi
if grep -q "FEED FROZEN" <<<"$chk"; then echo "  PASS: bank renders FROZEN before any source exists"
else echo "  NOTE: bank did not show FROZEN (unexpected, continuing)"; fi

echo; echo "=== 6. fund feeders + bob (alice) ==="
BOBADDR=$(gnokey list 2>/dev/null | awk -v k="demo-bob" '$2==k {for(i=1;i<=NF;i++) if($i=="addr:") print $(i+1)}' | head -1)
echo "demo-bob address: $BOBADDR"
[ -n "$BOBADDR" ] || { echo "FATAL: demo-bob key missing"; exit 1; }
send_tx() { # signer to amount
  local out
  out=$(printf '%s\n' "$PW" | gnokey maketx send -to "$2" -send "$3" \
    -gas-wanted 2000000 -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$1" 2>&1)
  echo "  [send $1 -> $2 $3] $(grep -E 'OK!|HEIGHT|Error' <<<"$out" | head -2 | tr '\n' ' ')"
  grep -q "OK!" <<<"$out" || { FAILS=$((FAILS+1)); tail -8 <<<"$out"; }
}
send_tx alice "$KU" 20000000ugnot
send_tx alice "$KR" 20000000ugnot
send_tx alice "$CG" 20000000ugnot
send_tx alice "$BOBADDR" 1100000000ugnot

call() { # signer pkgpath func args...  (simulate only first, then real)
  local signer="$1" pkg="$2" func="$3"; shift 3
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local sim real
  sim=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [sim] $(grep -E 'OK!|GAS USED|Error|error' <<<"$sim" | head -2 | tr '\n' ' ')"
  real=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  echo "  [tx]  $(grep -E 'OK!|HEIGHT|Error|error' <<<"$real" | head -3 | tr '\n' ' ')"
  if grep -q "OK!" <<<"$real"; then return 0
  else echo "  CALL FAILED: $signer $func"; tail -15 <<<"$real"; FAILS=$((FAILS+1)); return 1; fi
}

call_send() { # signer pkgpath func sendcoins args...
  local signer="$1" pkg="$2" func="$3" coins="$4"; shift 4
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local sim real
  sim=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" -send "$coins" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [sim -send $coins] $(grep -E 'OK!|GAS USED|Error|error' <<<"$sim" | head -2 | tr '\n' ' ')"
  real=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" -send "$coins" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  echo "  [tx  -send $coins] $(grep -E 'OK!|HEIGHT|Error|error' <<<"$real" | head -3 | tr '\n' ' ')"
  if grep -q "OK!" <<<"$real"; then return 0
  else echo "  CALL_SEND FAILED: $signer $func"; tail -15 <<<"$real"; FAILS=$((FAILS+1)); return 1; fi
}

render_bank() { gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1; }
expect_in() { # label needle haystack
  if grep -qF "$2" <<<"$3"; then echo "  PASS: $1"; else echo "  FAIL: $1 (missing: $2)"; FAILS=$((FAILS+1)); fi
}

echo; echo "=== 7. register the 3 sources on oracle v1 (admin=alice) ==="
call alice "$ORACLE" RegisterSource coingecko GNOT $CG
call alice "$ORACLE" RegisterSource kraken GNOT $KR
call alice "$ORACLE" RegisterSource kucoin GNOT $KU

echo; echo "=== 8. honest prices at 45000 (baseline) ==="
call feeder-kucoin    "$ORACLE" SubmitPrice kucoin GNOT 45000
call feeder-kraken    "$ORACLE" SubmitPrice kraken GNOT 45000
call feeder-coingecko "$ORACLE" SubmitPrice coingecko GNOT 45000
orc=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
expect_in "oracle answering at 0.045" "0.045000" "$orc"

echo; echo "=== 8b. verify the bank flipped FROZEN -> ANSWERING (deploy.sh already deployed it) ==="
chk=$(render_bank | head -20)
printf '%s\n' "$chk" | head -8 | sed 's/^/   bank: /'
printf '%s\n' "$chk" | grep -q "The Waag - bank" || { echo "FATAL: bank realm does not render"; exit 1; }
printf '%s\n' "$chk" | grep -q "ANSWERING at" || { echo "FATAL: bank renders but the feed is not ANSWERING"; exit 1; }
echo "  PASS: bank is ANSWERING now that the oracle has fresh prices"

echo; echo "=== 9. bob's vault: faucet, deposit, collateral, borrow at the exact cap ==="
call demo-bob "$BANK" Faucet 500000000
call demo-bob "$BANK" Deposit 400000000
call_send demo-bob "$BANK" AddCollateral 1000000000ugnot
call demo-bob "$BANK" Borrow 31500000
page=$(render_bank)
expect_in "bob vault row OK" "| OK |" "$page"
expect_in "borrowed out 31.5" "borrowed out:     31.500000 WUSD" "$page"

echo; echo "=== 10. crash the price 45000 -> 40950 -> 40000 (within the 10% guard) ==="
for p in 40950 40000; do
  call feeder-kucoin    "$ORACLE" SubmitPrice kucoin GNOT $p
  call feeder-kraken    "$ORACLE" SubmitPrice kraken GNOT $p
  call feeder-coingecko "$ORACLE" SubmitPrice coingecko GNOT $p
done
page=$(render_bank)
expect_in "bob is LIQUIDATABLE at 0.040" "LIQUIDATABLE" "$page"
echo "--- dashboard after the crash ---"
printf '%s\n' "$page" | sed -n '/## Borrowers/,$p' | head -6

echo; echo "=== 11. WATCHER DRY RUN (-simulate only: must find bob, never broadcast) ==="
# alice needs WUSD BEFORE the dry run: the Liquidate simulate executes the
# WUSD transfer from the caller and would fail on a zero balance. This is
# the rehearsal's step-10 faucet, done by hand so the dry run stays dry.
call alice "$BANK" Faucet 40000000
wout=$(GFEED_PASSWORD="$PW" "$HOME/gfeed-watcher" -once -simulate only \
  -remote "$RPC" -chainid dev -bank "$BANK" -key alice 2>&1)
printf '%s\n' "$wout"
expect_in "dry run reports the liquidatable vault" "1 liquidatable" "$wout"
expect_in "dry run computes the close-factor repay" "ACTION(dry)" "$wout"
page=$(render_bank)
expect_in "dry run changed nothing (bob still LIQUIDATABLE)" "LIQUIDATABLE" "$page"

echo; echo "=== 12. WATCHER REAL RUN (-faucet tops up alice's WUSD, then liquidates) ==="
wout=$(GFEED_PASSWORD="$PW" "$HOME/gfeed-watcher" -once \
  -remote "$RPC" -chainid dev -bank "$BANK" -key alice -faucet 40000000 2>&1)
wexit=$?
printf '%s\n' "$wout"
echo "watcher exit: $wexit"
expect_in "faucet top-up confirmed" "faucet top-up:" "$wout"
expect_in "liquidation broadcast confirmed (TX HASH present)" "TX HASH" "$wout"
expect_in "watcher verified the vault itself" "verified=true" "$wout"
[ "$wexit" = 0 ] && echo "  PASS: watcher exit 0" || { echo "  FAIL: watcher exit $wexit"; FAILS=$((FAILS+1)); }

echo; echo "=== 13. post-liquidation state + custody reconciliation ==="
page=$(render_bank)
expect_in "bob healthy again" "| OK |" "$page"
expect_in "debt halved to ~15.75 WUSD" "borrowed out:     15.75" "$page"
if grep -q "LIQUIDATABLE" <<<"$page"; then echo "  FAIL: a LIQUIDATABLE row remains"; FAILS=$((FAILS+1)); else echo "  PASS: no liquidatable rows remain"; fi
POOL=$(grep -oE 'held at g1[0-9a-z]+' <<<"$page" | grep -oE 'g1[0-9a-z]+' | head -1)
counter=$(grep "GNOT collateral:" <<<"$page" | grep -oE '[0-9]+\.[0-9]{6}' | head -1 | tr -d '.')
bal=$(gnokey query "bank/balances/$POOL" -remote "$RPC" 2>&1 | grep -oE '[0-9]+ugnot' | head -1 | grep -oE '[0-9]+')
echo "pool $POOL counter: $counter ugnot   native balance: $bal ugnot"
if [ -n "$counter" ] && [ "$counter" = "$bal" ]; then echo "  PASS: GNOT custody reconciles to the ugnot after the WATCHER liquidation"
else echo "  FAIL: custody mismatch"; FAILS=$((FAILS+1)); fi

echo; echo "=== 14. freeze the feed, then point the watcher at it (must report FROZEN, broadcast nothing) ==="
chainh() { render_bank | grep -oE 'chain height: [0-9]+' | grep -oE '[0-9]+' | head -1; }
hp=$(grep -oE 'published at height [0-9]+' <<<"$page" | grep -oE '[0-9]+' | head -1)
h0=$(chainh)
echo "median published at $hp, chain at $h0; pumping until age > 320"
pumped=0
for i in $(seq 1 420); do
  h=$(chainh); age=$(( h - hp ))
  [ "$age" -gt 320 ] && { echo "feed stale: height $h, median age $age after $pumped pump sends"; break; }
  out=$(printf '%s\n' "$PW" | gnokey maketx send -to "$BOBADDR" -send 1ugnot \
    -gas-wanted 2000000 -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin alice 2>&1)
  grep -q "OK!" <<<"$out" || { echo "  pump send $i NOT OK:"; tail -5 <<<"$out"; }
  pumped=$(( pumped + 1 ))
  [ $(( i % 25 )) = 0 ] && echo "  ...$i sends pumped, height $h, age $age"
done
h=$(chainh); age=$(( h - hp ))
if [ "$age" -le 320 ]; then echo "  FAIL: staleness window never passed (age $age)"; FAILS=$((FAILS+1)); fi
page=$(render_bank)
expect_in "dashboard frozen banner" "*** FEED FROZEN ***" "$page"
hbefore=$(chainh)
wout=$(GFEED_PASSWORD="$PW" "$HOME/gfeed-watcher" -once \
  -remote "$RPC" -chainid dev -bank "$BANK" -key alice -faucet 1000000 2>&1)
wexit=$?
printf '%s\n' "$wout"
expect_in "watcher reports the frozen feed" "FEED FROZEN" "$wout"
expect_in "watcher states it does nothing while frozen" "nothing to do this pass" "$wout"
[ "$wexit" = 0 ] && echo "  PASS: frozen pass exits 0 (waiting is not an error)" || { echo "  FAIL: frozen pass exit $wexit"; FAILS=$((FAILS+1)); }
if grep -q "ACTION " <<<"$wout"; then echo "  FAIL: watcher acted while frozen"; FAILS=$((FAILS+1)); else echo "  PASS: no liquidation attempted while frozen"; fi

echo; echo "=== 15. final dashboard (receipt) ==="
render_bank | head -30

echo; echo "############ M7.5 REHEARSAL RESULT ############"
if [ "$FAILS" = 0 ]; then echo "M7.5 WATCHER REHEARSAL CLEAN (0 failed checks)"; else echo "$FAILS CHECKS FAILED - inspect above"; fi
pkill -f "gnodev local" 2>/dev/null && echo "gnodev stopped"
echo "receipt: $RUNS/m75_watcher_gnodev.log"
echo REHEARSAL_DONE
} 2>&1 | tee "$RUNS/m75_watcher_gnodev.log"
