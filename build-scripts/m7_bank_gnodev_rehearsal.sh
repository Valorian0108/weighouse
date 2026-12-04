#!/usr/bin/env bash
# M7.3 gnodev rehearsal: the bank realm on a real local chain (discipline #6).
#
# Sequence: fresh gnodev -> deploy.sh (feedmath/oracle/demo) -> addpkg
# lendmath -> fund feeders+bob -> RegisterSource x3 -> honest prices ->
# addpkg bank (the oracle answers BEFORE the bank exists: same order as
# the Onyx deploy, and the bank survives an empty oracle anyway - revive()
# gate + TestRenderBeforeRegistration) -> FULL user flow (faucet, deposit,
# collateral with -send, borrow at the exact cap, repay, remove, withdraw)
# -> price crash within the deviation guard -> permissionless liquidation by
# alice -> exact GNOT custody reconciliation (dashboard counter vs the
# realm's native balance) -> pump cheap sends past the 300-block staleness
# window -> frozen-feed split proven LIVE (Borrow refuses via simulate,
# Repay stays open, dashboard shows the frozen banner).
#
# Every user call runs -simulate only FIRST, then broadcasts (discipline #6).
# Receipt: gfeed-runs/m7_bank_gnodev_rehearsal.log (this script, tee'd) +
# gfeed-runs/m7_bank_gnodev.log (node). Success rule per S13: "OK!" in
# output; exit codes not trusted.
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
echo "=== M7.3 bank gnodev rehearsal: $(date '+%F %T %z') ==="

echo; echo "=== 0. repo state (bank files expected uncommitted) ==="
cd "$REPO" || exit 1
git log --oneline -1
echo "dirty files: $(git status --porcelain | wc -l)"

echo; echo "=== 1. start gnodev detached (fresh chain), persistent log ==="
pkill -f "gnodev local" 2>/dev/null; sleep 1
cd "$HOME" || exit 1
nohup gnodev local -no-watch > "$RUNS/m7_bank_gnodev.log" 2>&1 &
echo $! > "$RUNS/m7_bank_gnodev.pid"
echo "gnodev pid $(cat "$RUNS/m7_bank_gnodev.pid")"

echo; echo "=== 2. readiness probe (FUNCTIONAL: a real balance query must succeed) ==="
# gnodev answers /health via its proxy within seconds, but every abci_query
# returns 502 until the inner node finishes loading (~11s, seen in the node
# log: "node is ready took=10.98s"). Only a real query proves readiness.
ready=0
for i in $(seq 1 120); do
  out=$(gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1)
  if ! printf '%s' "$out" | grep -qE "502|connection refused|proxy error|i/o timeout"; then
    ready=1; echo "node truly ready after ~${i}s"; break
  fi
  sleep 1
done
[ "$ready" = 1 ] || { echo "FATAL: node never became ready"; tail -20 "$RUNS/m7_bank_gnodev.log"; exit 1; }
echo "alice funds on fresh chain: $(gnokey query bank/balances/$NS -remote "$RPC" 2>&1 | head -2 | tr '\n' ' ')"

echo; echo "=== 3. deploy.sh local deploy (feedmath, oracle v0/v1, demo v0/v1) ==="
D="$REPO/scripts/deploy.sh"
sed -i 's/\r$//' "$D"
dep=$(bash "$D" local deploy 2>&1)
printf '%s\n' "$dep" | grep -E "SKIP|DEPLOY|OK!|HEIGHT|Error" | head -20
# Foundation step: without feedmath/oracle/demo nothing else can work, so a
# failure here kills the run immediately instead of burning 15 min on garbage.
printf '%s\n' "$dep" | grep -q "deploy.sh done" || { echo "FATAL: deploy.sh failed"; printf '%s\n' "$dep" | tail -20; exit 1; }

addpkg_one() { # pkgpath pkgdir fallback-gw
  local pp="$1" pd="$2" fb="$3" simout sug gw out fee
  fee=$(( fb / 40 )) # keep the proven local ratio ~0.025 ugnot/gas
  echo "-- [1/2] simulate addpkg: $pp"
  simout=$(printf '%s\n' "$PW" | gnokey maketx addpkg -pkgpath "$pp" -pkgdir "$pd" \
    -gas-fee "${fee}ugnot" -gas-wanted "$fb" -simulate only \
    -chainid $CHAINID -remote $RPC -insecure-password-stdin alice 2>&1)
  { grep -E "GAS USED|STORAGE|TOTAL TX COST|Error|already exists" <<<"$simout" | head -6 || echo "(no estimate lines)"; } | sed 's/^/   sim: /'
  sug=$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)
  [ -z "$sug" ] && sug=$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)
  # A failed simulate (seen: std.UnauthorizedError on addpkg sims in gnodev,
  # while the REAL deploy right after succeeds - oracle/v0 did exactly that
  # in this same run) yields "suggested gas-wanted: 0". Treat anything tiny
  # or unparsable as garbage and use the fallback.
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
  # Foundation step: bank/lendmath must exist or the whole rehearsal is moot.
  grep -q "OK!" <<<"$out" || { echo "FATAL: DEPLOY FAILED: $pp"; tail -15 <<<"$out"; exit 1; }
}

echo; echo "=== 4. addpkg lendmath (bank follows AFTER the oracle answers: the Onyx order) ==="
addpkg_one "$LENDMATH" "$REPO/contracts/p/lendmath/v0" 60000000

echo; echo "=== 5. resolve demo-bob, fund feeders + bob locally (alice) ==="
BOBADDR=$(gnokey list 2>/dev/null | awk -v k="demo-bob" '$2==k {for(i=1;i<=NF;i++) if($i=="addr:") print $(i+1)}' | head -1)
echo "demo-bob address: $BOBADDR"
[ -n "$BOBADDR" ] || { echo "FATAL: demo-bob key missing"; FAILS=$((FAILS+1)); }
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

sim_only() { # label expect(OK|frozen) signer pkgpath func args...
  local label="$1" expect="$2" signer="$3" pkg="$4" func="$5"; shift 5
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local sim
  sim=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [$label] $(grep -E 'OK!|GAS USED|Error|error|frozen' <<<"$sim" | head -3 | tr '\n' ' ')"
  case "$expect" in
    OK)     if grep -q "GAS USED" <<<"$sim" && ! grep -q "Error" <<<"$sim"; then echo "  PASS: $label simulated clean"
            else echo "  FAIL: $label should simulate clean"; FAILS=$((FAILS+1)); fi ;;
    frozen) if grep -q "frozen" <<<"$sim"; then echo "  PASS: $label refused while frozen"
            else echo "  FAIL: $label should refuse with 'frozen'"; FAILS=$((FAILS+1)); fi ;;
  esac
}

render_bank() { gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1; }
expect_in() { # label needle haystack
  if grep -qF "$2" <<<"$3"; then echo "  PASS: $1"; else echo "  FAIL: $1 (missing: $2)"; FAILS=$((FAILS+1)); fi
}

echo; echo "=== 6. register the 3 sources on oracle v1 (admin=alice) ==="
call alice "$ORACLE" RegisterSource coingecko GNOT $CG
call alice "$ORACLE" RegisterSource kraken GNOT $KR
call alice "$ORACLE" RegisterSource kucoin GNOT $KU

echo; echo "=== 7. honest prices at 45000 (baseline) ==="
call feeder-kucoin    "$ORACLE" SubmitPrice kucoin GNOT 45000
call feeder-kraken    "$ORACLE" SubmitPrice kraken GNOT 45000
call feeder-coingecko "$ORACLE" SubmitPrice coingecko GNOT 45000
orc=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
expect_in "oracle answering at 0.045" "0.045000" "$orc"

echo; echo "=== 7b. addpkg bank NOW (oracle answers first, mirrors the Onyx order) ==="
addpkg_one "$BANK" "$REPO/contracts/r/bank/v1" 300000000
echo "-- post-deploy existence check (bank renders, feed ANSWERING) --"
chk=$(gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1 | head -20)
printf '%s\n' "$chk" | head -3 | sed 's/^/   bank: /'
printf '%s\n' "$chk" | grep -q "The Waag - bank" || { echo "FATAL: bank realm does not render after deploy"; exit 1; }
printf '%s\n' "$chk" | grep -q "ANSWERING at" || { echo "FATAL: bank renders but the feed is not ANSWERING"; exit 1; }

echo; echo "=== 8. bank user flow (bob = demo-bob), simulate-then-real ==="
echo "-- 8.1 faucet 500 WUSD"
call demo-bob "$BANK" Faucet 500000000
echo "-- 8.2 deposit 400 WUSD"
call demo-bob "$BANK" Deposit 400000000
echo "-- 8.3 add collateral: 1000 GNOT attached to the call"
call_send demo-bob "$BANK" AddCollateral 1000000000ugnot
echo "-- 8.4 borrow the exact 70% cap (31.5 WUSD)"
call demo-bob "$BANK" Borrow 31500000
page=$(render_bank)
expect_in "dashboard ANSWERING at 0.045"   "ANSWERING at \$0.045000 per GNOT" "$page"
expect_in "savings supplied 1400"          "savings supplied: 1400.000000 WUSD" "$page"
expect_in "borrowed out 31.5"              "borrowed out:     31.500000 WUSD" "$page"
expect_in "GNOT collateral 1000"           "GNOT collateral:  1000.000000 GNOT" "$page"
expect_in "seed disclosure"                "protocol seed: 1000.000000 WUSD deposited at deploy, locked forever" "$page"
expect_in "faucet disclosure"              "unbounded testnet money, minted by the open faucet" "$page"
expect_in "bob vault row OK"               "| OK |" "$page"
echo "-- 8.5 repay 1.5 WUSD"
call demo-bob "$BANK" Repay 1500000
echo "-- 8.6 remove 10 GNOT (stays inside the 70% limit)"
call demo-bob "$BANK" RemoveCollateral 10000000
echo "-- 8.7 withdraw 100 WUSD of shares"
call demo-bob "$BANK" Withdraw 100000000

echo; echo "=== 9. crash the price 45000 -> 40950 -> 40000 (within the 10% guard) ==="
for p in 40950 40000; do
  call feeder-kucoin    "$ORACLE" SubmitPrice kucoin GNOT $p
  call feeder-kraken    "$ORACLE" SubmitPrice kraken GNOT $p
  call feeder-coingecko "$ORACLE" SubmitPrice coingecko GNOT $p
done
page=$(render_bank)
expect_in "bob is LIQUIDATABLE at 0.040" "LIQUIDATABLE" "$page"
echo "--- dashboard after the crash ---"
printf '%s\n' "$page" | sed -n '/## Feed/,/^$/p; /## Borrowers/,$p' | head -20

echo; echo "=== 10. permissionless liquidation by alice (close-factor max) ==="
call alice "$BANK" Faucet 40000000
call alice "$BANK" Liquidate "$BOBADDR" 15000000
page=$(render_bank)
expect_in "bob healthy again after liquidation" "| OK |" "$page"
expect_in "debt halved to ~15 WUSD" "borrowed out:     15.0000" "$page"
if grep -q "LIQUIDATABLE" <<<"$page"; then echo "  FAIL: bob should not be liquidatable after"; FAILS=$((FAILS+1)); else echo "  PASS: no liquidatable rows remain"; fi

echo; echo "=== 11. exact GNOT custody reconciliation (counter vs native balance) ==="
POOL=$(grep -oE 'held at g1[0-9a-z]+' <<<"$page" | grep -oE 'g1[0-9a-z]+' | head -1)
echo "pool address from dashboard: $POOL"
counter=$(grep "GNOT collateral:" <<<"$page" | grep -oE '[0-9]+\.[0-9]{6}' | head -1 | tr -d '.')
bal=$(gnokey query "bank/balances/$POOL" -remote "$RPC" 2>&1 | grep -oE '[0-9]+ugnot' | head -1 | grep -oE '[0-9]+')
echo "dashboard counter: $counter ugnot   native balance: $bal ugnot"
if [ -n "$counter" ] && [ "$counter" = "$bal" ]; then echo "  PASS: GNOT custody reconciles to the ugnot"
else echo "  FAIL: GNOT custody mismatch"; FAILS=$((FAILS+1)); fi
cash=$(grep "liquidity (cash):" <<<"$page" | grep -oE '[0-9]+\.[0-9]{6}' | head -1 | tr -d '.')
echo "cash line: $cash (expected 1285000000 +/- interest dust)"
if [ -n "$cash" ] && [ "$cash" -ge 1284990000 ] && [ "$cash" -le 1285010000 ]; then echo "  PASS: cash within dust of the hand-derived 1285000000"
else echo "  FAIL: cash outside dust range"; FAILS=$((FAILS+1)); fi
echo "-- best-effort qeval probes (not gated) --"
gnokey query "vm/qeval" -remote "$RPC" -data "$BANK
BalanceOf($BOBADDR)" 2>&1 | head -3
gnokey query "vm/qeval" -remote "$RPC" -data "$BANK
DebtOf($BOBADDR)" 2>&1 | head -3

echo; echo "=== 12. freeze the feed live: pump the chain past the 300-block staleness window ==="
# Idle gnodev only produces ~6 blocks/min (run3 receipt), so waiting out 300+
# blocks would take ~50 min. Instead pump cheap 1ugnot sends: each tx lands in
# roughly one block. The median's publish height comes from the dashboard.
# chainh reads the height from the dashboard render (qrender is proven;
# curl /status is not proven on local gnodev).
chainh() { render_bank | grep -oE 'chain height: [0-9]+' | grep -oE '[0-9]+' | head -1; }
page=$(render_bank)
hp=$(grep -oE 'published at height [0-9]+' <<<"$page" | grep -oE '[0-9]+' | head -1)
if [ -z "$hp" ]; then echo "  FAIL: no published median height on the dashboard"; FAILS=$((FAILS+1)); hp=0; fi
h0=$(chainh)
echo "median published at $hp, chain at $h0 (age $(( h0 - hp ))); pumping until age > 320"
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
expect_in "dashboard shows the frozen banner" "*** FEED FROZEN ***" "$page"
expect_in "frozen banner states the split" "Borrow, RemoveCollateral and Liquidate refuse while frozen." "$page"
expect_in "bob vault row frozen, numbers kept" "| FROZEN |" "$page"
sim_only "Borrow refuses while frozen"  frozen demo-bob "$BANK" Borrow 1000000
sim_only "Repay stays open while frozen" OK    demo-bob "$BANK" Repay 1000000
sim_only "Withdraw stays open (frozen)"  OK    demo-bob "$BANK" Withdraw 1000000
sim_only "Faucet stays open (frozen)"    OK    alice     "$BANK" Faucet 1000000

echo; echo "=== 13. final dashboard (receipt) ==="
render_bank | head -30

echo; echo "############ REHEARSAL RESULT ############"
if [ "$FAILS" = 0 ]; then echo "M7.3 BANK REHEARSAL CLEAN (0 failed checks)"; else echo "$FAILS CHECKS FAILED - inspect above"; fi
pkill -f "gnodev local" 2>/dev/null && echo "gnodev stopped"
echo "receipt: $RUNS/m7_bank_gnodev_rehearsal.log"
echo REHEARSAL_DONE
} 2>&1 | tee "$RUNS/m7_bank_gnodev_rehearsal.log"
