#!/usr/bin/env bash
# M8.4 gnodev rehearsal: the SEVEN call shapes the app's wallet.js sends to
# Adena (DoContract -> /vm.m_call {caller, send, pkg_path, func, args}),
# rehearsed against a fresh local chain before any real signature exists.
#
# App-exact shapes (bank.astro sign handlers -> sendCall):
#   Faucet([amt])            Deposit([amt])          Withdraw([shares])
#   AddCollateral([] , send "<amt>ugnot")
#   Borrow([amt])            Repay([amt])            RemoveCollateral([amt])
# Every one runs -simulate only FIRST, then broadcasts (discipline #6).
#
# Deploys are NOT repeated here: gfeed/scripts/deploy.sh (ledger O16) owns the
# ordered, idempotent, simulate-first deploy of all seven packages including
# lendmath and bank (read 2026-12-03). On a fresh chain this means the bank
# realm exists BEFORE any price is submitted - a stricter order than Onyx's
# (oracle answered first there) - so this run also proves live that the bank
# survives an empty oracle and picks the feed up once sources register and
# publish (assetRegistered probe + TestRenderBeforeRegistration at unit level).
#
# Refusal mirrors: the five refusals the UI computes locally are also proven
# ON-CHAIN here as simulate-only panics with the contract's own words
# (borrowing.gno / saving.gno / lendmath.gno, read 2026-12-03):
#   Borrow over cap                -> "borrow exceeds the 70% LTV limit"
#   Remove all collateral          -> "removal would push the position over the 70% borrow limit"
#   Withdraw more shares than held -> "not enough saver shares"
#   Faucet over 1000 WUSD          -> "lendmath: amount must be > 0 and <= MaxAmountMicro"
#   Deposit over balance           -> "insufficient WUSD balance"
#
# Freeze refusals are NOT re-pumped here: m7_bank_gnodev_rehearsal.log proved
# them locally (420 pump sends) and M8.3 proved the UI's frozen behaviour
# against the LIVE frozen Onyx feed (gfeed-runs/m8_3_geometry.log).
#
# Read path: the saver lane reads via vm/qeval with "<pkg>.<expr>" (syntax
# proven against Onyx 2026-12-03, app/qa/qeval_probe.py; Onyx rejects the
# newline form). Local gnodev may be an older build: both syntaxes are tried,
# the gate is that PoolSnapshot evaluates and its supplied total cross-agrees
# with the qrender "savings supplied" line within interest dust.
#
# Receipt: gfeed-runs/m8_4_rehearsal.log (tee'd) + m8_4_gnodev.log (node).
# Success rule per S13: "OK!" in output; exit codes not trusted.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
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
echo "=== M8.4 app-shapes gnodev rehearsal: $(date '+%F %T %z') ==="

echo; echo "=== 0. repo state ==="
cd "$REPO" || exit 1
git log --oneline -1

echo; echo "=== 1. start gnodev detached (fresh chain), persistent log ==="
pkill -f "gnodev local" 2>/dev/null; sleep 1
cd "$HOME" || exit 1
nohup gnodev local -no-watch > "$RUNS/m8_4_gnodev.log" 2>&1 &
echo $! > "$RUNS/m8_4_gnodev.pid"
echo "gnodev pid $(cat "$RUNS/m8_4_gnodev.pid")"

echo; echo "=== 2. readiness probe (FUNCTIONAL: a real balance query must succeed) ==="
ready=0
for i in $(seq 1 120); do
  out=$(gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1)
  if ! printf '%s' "$out" | grep -qE "502|connection refused|proxy error|i/o timeout"; then
    ready=1; echo "node truly ready after ~${i}s"; break
  fi
  sleep 1
done
[ "$ready" = 1 ] || { echo "FATAL: node never became ready"; tail -20 "$RUNS/m8_4_gnodev.log"; exit 1; }

echo; echo "=== 3. deploy.sh local deploy (all seven packages, simulate-first) ==="
D="$REPO/scripts/deploy.sh"
sed -i 's/\r$//' "$D"
dep=$(bash "$D" local deploy 2>&1)
printf '%s\n' "$dep" | grep -E "SKIP|DEPLOY:|OK!|HEIGHT|Error" | head -40
printf '%s\n' "$dep" | grep -q "deploy.sh done" || { echo "FATAL: deploy.sh failed"; printf '%s\n' "$dep" | tail -20; exit 1; }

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

call_send() { # signer pkgpath func sendcoins args...  (the app's AddCollateral shape)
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

refuse_sim() { # label needle signer func args...  (simulate ONLY: must panic with needle)
  # Gate: the contract's own words present AND the sim reports a tx error.
  # NOTE: a panicking simulate STILL prints GAS USED (gas is metered on
  # revert), so absence of GAS USED is NOT a refusal signal (caught live in
  # this run's first attempt: five correct panics misjudged FAIL).
  local label="$1" needle="$2" signer="$3" func="$4"; shift 4
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local sim
  sim=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$BANK" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [$label] $(grep -E 'Error|panic|refused|limit|shares|balance|MaxAmountMicro' <<<"$sim" | head -3 | tr '\n' ' ')"
  if grep -qF "$needle" <<<"$sim" && grep -qF -- "--= Error =--" <<<"$sim"; then
    echo "  PASS: $label refused on-chain with the contract's own words"
  else
    echo "  FAIL: $label should simulate-panic with: $needle"; FAILS=$((FAILS+1))
  fi
}

expect_in() { # label needle haystack
  if grep -qF "$2" <<<"$3"; then echo "  PASS: $1"; else echo "  FAIL: $1 (missing: $2)"; FAILS=$((FAILS+1)); fi
}
render_bank() { gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1; }

echo; echo "=== 4. bank exists BEFORE any price (stricter than Onyx): render must survive ==="
pre=$(render_bank)
expect_in "bank renders with an empty oracle" "The Waag - bank" "$pre"
if grep -q "ANSWERING at" <<<"$pre"; then echo "  FAIL: feed should not answer before registration"; FAILS=$((FAILS+1)); else echo "  PASS: no invented price before sources exist"; fi

echo; echo "=== 5. register the 3 sources, honest prices at 45000, bank picks the feed up ==="
call alice "$ORACLE" RegisterSource coingecko GNOT $CG
call alice "$ORACLE" RegisterSource kraken GNOT $KR
call alice "$ORACLE" RegisterSource kucoin GNOT $KU
call feeder-kucoin    "$ORACLE" SubmitPrice kucoin GNOT 45000
call feeder-kraken    "$ORACLE" SubmitPrice kraken GNOT 45000
call feeder-coingecko "$ORACLE" SubmitPrice coingecko GNOT 45000
orc=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
expect_in "oracle answering at 0.045" "0.045000" "$orc"
page=$(render_bank)
expect_in "bank picked the feed up live" "ANSWERING at \$0.045000 per GNOT" "$page"

echo; echo "=== 6. fund demo-bob ==="
BOBADDR=$(gnokey list 2>/dev/null | awk -v k="demo-bob" '$2==k {for(i=1;i<=NF;i++) if($i=="addr:") print $(i+1)}' | head -1)
echo "demo-bob address: $BOBADDR"
[ -n "$BOBADDR" ] || { echo "FATAL: demo-bob key missing"; exit 1; }
out=$(printf '%s\n' "$PW" | gnokey maketx send -to "$BOBADDR" -send 1100000000ugnot \
  -gas-wanted 2000000 -gas-fee $GF -chainid $CHAINID -remote $RPC \
  -insecure-password-stdin alice 2>&1)
grep -q "OK!" <<<"$out" || { echo "FATAL: funding bob failed"; tail -8 <<<"$out"; exit 1; }
echo "  bob funded: $(grep -E 'OK!|HEIGHT' <<<"$out" | tr '\n' ' ')"

echo; echo "=== 7. THE APP'S SEVEN SHAPES, simulate-then-real ==="
echo "-- 7.1 saver: Faucet([500000000])"
call demo-bob "$BANK" Faucet 500000000
echo "-- 7.2 saver: Deposit([400000000])"
call demo-bob "$BANK" Deposit 400000000
echo "-- 7.3 borrower: AddCollateral([], send 1000000000ugnot)"
call_send demo-bob "$BANK" AddCollateral 1000000000ugnot
echo "-- 7.4 borrower: Borrow([31500000]) = the exact 70% cap at 0.045"
call demo-bob "$BANK" Borrow 31500000
page=$(render_bank)
expect_in "borrowed out 31.5"    "borrowed out:     31.500000 WUSD" "$page"
expect_in "GNOT collateral 1000" "GNOT collateral:  1000.000000 GNOT" "$page"
expect_in "bob vault row OK"     "| OK |" "$page"
echo "-- 7.5 borrower: Repay([1500000])"
call demo-bob "$BANK" Repay 1500000
echo "-- 7.6 borrower: RemoveCollateral([10000000])"
call demo-bob "$BANK" RemoveCollateral 10000000
echo "-- 7.7 saver: Withdraw([100000000]) shares"
call demo-bob "$BANK" Withdraw 100000000

echo; echo "=== 8. refusal mirrors: the UI's five local refusals, on-chain ==="
# Amounts stay INSIDE lendmath's legal range so each call reaches the guard
# the UI mirrors: an out-of-range amount panics earlier at MustValidAmount /
# MustValidTotal (also a refusal, but not the mirror's words). bob holds
# 300000000 shares and ~230 WUSD at this point in the run.
refuse_sim "Borrow over the 70% cap"        "borrow exceeds the 70% LTV limit" demo-bob Borrow 99000000
refuse_sim "Remove all collateral"          "removal would push the position over the 70% borrow limit" demo-bob RemoveCollateral 990000000
refuse_sim "Withdraw one share over held"   "not enough saver shares" demo-bob Withdraw 300000001
refuse_sim "Faucet over 1000 WUSD"          "lendmath: amount must be > 0 and <= MaxAmountMicro" demo-bob Faucet 1000000001
refuse_sim "Deposit over balance"          "insufficient WUSD balance" demo-bob Deposit 999000000

echo; echo "=== 9. the app's qeval read path (saver lane) ==="
qeval_try() { gnokey query "vm/qeval" -remote "$RPC" -data "$BANK.$1" 2>&1; }
snap_dot=$(qeval_try "PoolSnapshot()")
if grep -qE '\(([0-9]+) int64\)' <<<"$snap_dot"; then
  echo "  dot syntax works on this gnodev build"
  snap="$snap_dot"; QEVAL_SYNTAX="dot"
else
  echo "  dot syntax rejected locally (Onyx proof stands: app/qa/qeval_probe.py); trying newline syntax"
  snap=$(gnokey query "vm/qeval" -remote "$RPC" -data "$BANK
PoolSnapshot()" 2>&1)
  QEVAL_SYNTAX="newline"
fi
sup_qeval=$(grep -oE '\([0-9]+ int64\)' <<<"$snap" | head -1 | tr -d '() int64' | tr -d ' ')
echo "  PoolSnapshot via $QEVAL_SYNTAX syntax: supplied=$sup_qeval (first tuple element)"
[ -n "$sup_qeval" ] || { echo "  FAIL: PoolSnapshot did not evaluate via either syntax"; FAILS=$((FAILS+1)); }
page=$(render_bank)
sup_render=$(grep "savings supplied:" <<<"$page" | grep -oE '[0-9]+\.[0-9]{6}' | head -1 | tr -d '.')
echo "  qrender savings supplied: $sup_render"
if [ -n "$sup_qeval" ] && [ -n "$sup_render" ]; then
  diff=$(( sup_qeval > sup_render ? sup_qeval - sup_render : sup_render - sup_qeval ))
  if [ "$diff" -le 10000 ]; then echo "  PASS: qeval and qrender agree on supplied within 0.01 WUSD of interest dust (diff $diff)"
  else echo "  FAIL: qeval/qrender supplied disagree by $diff"; FAILS=$((FAILS+1)); fi
else
  echo "  FAIL: could not parse supplied from both paths"; FAILS=$((FAILS+1))
fi
for e in "SaverSharesOf(address(\"$BOBADDR\"))" "SaverBalanceMicro(address(\"$BOBADDR\"))" "BalanceOf(address(\"$BOBADDR\"))" "SeedSharesLocked()"; do
  if [ "$QEVAL_SYNTAX" = dot ]; then r=$(qeval_try "$e"); else r=$(gnokey query "vm/qeval" -remote "$RPC" -data "$BANK
$e" 2>&1); fi
  echo "  qeval $e => $(grep -oE '\(-?[0-9]+ int64\)' <<<"$r" | head -1)"
done

echo; echo "=== 10. final dashboard (receipt) ==="
render_bank | head -30

echo; echo "############ REHEARSAL RESULT ############"
if [ "$FAILS" = 0 ]; then echo "M8.4 APP-SHAPES REHEARSAL CLEAN (0 failed checks)"; echo "OK!"; else echo "$FAILS CHECKS FAILED - inspect above"; fi
pkill -f "gnodev local" 2>/dev/null && echo "gnodev stopped"
echo "receipt: $RUNS/m8_4_rehearsal.log"
echo REHEARSAL_DONE
} 2>&1 | tee "$RUNS/m8_4_rehearsal.log"
