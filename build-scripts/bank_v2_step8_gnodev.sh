#!/usr/bin/env bash
# Bank v2 Step 8 combined gnodev rehearsal: exact repeat-mint ceiling
# accounting (FV1), per-position cap, Pause refusing attached coins (FV3),
# a short pause matrix, and the D2 split-fresh-pair proof live: the bank
# precheck passes, every price-dependent entry refuses atomically with the
# oracle's own stale message, price-free exits stay open, and the feed
# self-heals with no admin action. The staleness window is shortened via
# the oracle's own admin SetConfig so the rehearsal exercises the exact
# O23 stand-aside code path without waiting 300 blocks; the production
# 300-block shape is pinned by TestSecuritySplitFreshPairRefusesAtomically.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
CDPMATH="gno.land/p/$NS/waag/cdpmath/v0"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
BANK="gno.land/r/$NS/waag/bank/v2"
KU=g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
KR=g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
CG=g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw
ALICEADDR=g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh
GW=30000000; GF=3000000ugnot
RUNS="/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs"
REPO="/mnt/c/Users/USER/weighhouse-mainnet/gfeed"
FAILS=0

{
trap 'pkill -f "gnodev local" 2>/dev/null' EXIT
echo "=== bank v2 step 8 gnodev rehearsal: $(date '+%F %T %z') ==="

echo; echo "=== 0. unit gates (bank fmt, lint, tests; cdpmath fmt, lint, tests) ==="
cd "$REPO/contracts/r/bank/v2" || exit 1
/home/user_realz/.gno/bin/gno fmt -diff . 2>&1; echo "BANK_FMT_EXIT=$?"
/home/user_realz/.gno/bin/gno lint . 2>&1; echo "BANK_LINT_EXIT=$?"
/home/user_realz/.gno/bin/gno test . 2>&1 | tail -2; echo "BANK_TEST_EXIT=$?"
cd "$REPO/contracts/p/cdpmath/v0" || exit 1
/home/user_realz/.gno/bin/gno fmt -diff . 2>&1; echo "CDPMATH_FMT_EXIT=$?"
/home/user_realz/.gno/bin/gno lint . 2>&1; echo "CDPMATH_LINT_EXIT=$?"
/home/user_realz/.gno/bin/gno test . 2>&1 | tail -2; echo "CDPMATH_TEST_EXIT=$?"
cd "$HOME" || exit 1

echo; echo "=== 1. start gnodev (fresh chain) ==="
pkill -f "gnodev local" 2>/dev/null; sleep 1
nohup gnodev local -no-watch > "$RUNS/bank_v2_step8_node.log" 2>&1 &
echo "gnodev pid $!"
ready=0
for i in $(seq 1 120); do
  out=$(gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1)
  if ! printf '%s' "$out" | grep -qE "502|connection refused|proxy error|i/o timeout"; then
    ready=1; echo "node ready after ~${i}s"; break
  fi
  sleep 1
done
[ "$ready" = 1 ] || { echo "FATAL: node never became ready"; exit 1; }

echo; echo "=== 2. deploy proven stack ==="
D="$REPO/scripts/deploy.sh"; sed -i 's/\r$//' "$D"
dep=$(bash "$D" local deploy 2>&1)
printf '%s\n' "$dep" | grep -E "SKIP|DEPLOY|OK!|HEIGHT|Error" | head -20
printf '%s\n' "$dep" | grep -q "deploy.sh done" || { echo "FATAL: deploy.sh failed"; exit 1; }

send_tx() { # signer to amount
  local out
  out=$(printf '%s\n' "$PW" | gnokey maketx send -to "$2" -send "$3" \
    -gas-wanted 2000000 -gas-fee 2000000ugnot -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$1" 2>&1)
  echo "  [send $1 -> $2 $3] $(grep -E 'OK!|HEIGHT|Error' <<<"$out" | head -2 | tr '\n' ' ')"
  grep -q "OK!" <<<"$out" || { FAILS=$((FAILS+1)); tail -8 <<<"$out"; }
  sleep 1
}

echo; echo "=== 3. fund feeders and demo-bob ==="
BOBADDR=$(gnokey list 2>/dev/null | awk -v k="demo-bob" '$2==k {for(i=1;i<=NF;i++) if($i=="addr:") print $(i+1)}' | head -1)
echo "demo-bob address: $BOBADDR"
[ -n "$BOBADDR" ] || { echo "FATAL: demo-bob key missing"; exit 1; }
send_tx alice "$KU" 20000000ugnot
send_tx alice "$KR" 20000000ugnot
send_tx alice "$CG" 20000000ugnot
send_tx alice "$BOBADDR" 2200000000ugnot

call() { # signer pkgpath func args...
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
  if grep -q "OK!" <<<"$real"; then sleep 1; return 0
  else echo "  CALL FAILED: $signer $func"; tail -15 <<<"$real"; FAILS=$((FAILS+1)); return 1; fi
}

call_send() { # signer pkgpath func coins args...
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
  if grep -q "OK!" <<<"$real"; then sleep 1; return 0
  else echo "  CALL_SEND FAILED: $signer $func"; tail -15 <<<"$real"; FAILS=$((FAILS+1)); return 1; fi
}

sim_refuse() { # label needle signer pkgpath func [-send coins] args...
  local label="$1" needle="$2" signer="$3" pkg="$4" func="$5"; shift 5
  local coins=""; if [ "${1:-}" = "-send" ]; then coins="$2"; shift 2; fi
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local sim
  sim=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" \
    ${coins:+-send "$coins"} $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [$label] $(grep -E 'GAS USED|Error|error|paused|frozen|stale|cap|coins' <<<"$sim" | head -3 | tr '\n' ' ')"
  if grep -q "$needle" <<<"$sim"; then echo "  PASS: $label refused ($needle)"
  else echo "  FAIL: $label should refuse with '$needle'"; FAILS=$((FAILS+1)); fi
}

addpkg_one() { # pkgpath pkgdir fallback-gw
  local pp="$1" pd="$2" fb="$3" out gw fee attempt
  gw="$fb"; fee=$(( gw / 40 ))
  for attempt in 1 2; do
    echo "-- addpkg $pp attempt $attempt (gas-wanted $gw, fee ${fee}ugnot)"
    out=$(printf '%s\n' "$PW" | gnokey maketx addpkg -pkgpath "$pp" -pkgdir "$pd" \
      -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
      -chainid $CHAINID -remote $RPC -insecure-password-stdin alice 2>&1)
    grep -E "OK!|HEIGHT|Error|Data:" <<<"$out" | head -4 | sed 's/^/   tx: /'
    if grep -q "OK!" <<<"$out"; then sleep 2; return 0; fi
    if grep -q "already exists" <<<"$out"; then echo "   package already exists, continuing"; return 0; fi
    sleep 3
  done
  echo "FATAL: deploy failed: $pp"; tail -15 <<<"$out"; exit 1
}

eqv() { # label want expr
  local got
  got=$(gnokey query "vm/qeval" -remote "$RPC" -data "$3" 2>&1)
  echo "  [$1] $(printf '%s' "$got" | tr '\n' ' ')"
  if grep -qF "($2 int64)" <<<"$got"; then echo "  PASS: $1 = $2"
  else echo "  FAIL: $1 want ($2 int64)"; FAILS=$((FAILS+1)); fi
}
eqbool() { # label want expr
  local got
  got=$(gnokey query "vm/qeval" -remote "$RPC" -data "$3" 2>&1)
  echo "  [$1] $(printf '%s' "$got" | tr '\n' ' ')"
  if grep -qF "($2 bool)" <<<"$got"; then echo "  PASS: $1 = $2"
  else echo "  FAIL: $1 want ($2 bool)"; FAILS=$((FAILS+1)); fi
}
expect_in() { if grep -qF "$2" <<<"$3"; then echo "  PASS: $1"; else echo "  FAIL: $1 (missing: $2)"; FAILS=$((FAILS+1)); fi }
expect_absent() { if grep -qF "$2" <<<"$3"; then echo "  FAIL: $1 (found: $2)"; FAILS=$((FAILS+1)); else echo "  PASS: $1"; fi }

echo; echo "=== 4. oracle at 0.045 ==="
call alice "$ORACLE" RegisterSource coingecko GNOT $CG
call alice "$ORACLE" RegisterSource kraken GNOT $KR
call alice "$ORACLE" RegisterSource kucoin GNOT $KU
call feeder-kucoin "$ORACLE" SubmitPrice kucoin GNOT 45000
call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT 45000

echo; echo "=== 5. deploy cdpmath and bank/v2 ==="
addpkg_one "$CDPMATH" "$REPO/contracts/p/cdpmath/v0" 90000000
addpkg_one "$BANK" "$REPO/contracts/r/bank/v2" 400000000

echo; echo "=== 6. core flow: bob mints 10 WUSD / 1000 GNOT, saves 1, repeat-mints 5 (FV1 accounting) ==="
call_send demo-bob "$BANK" Mint 1000000000ugnot 10000000
eqv "bob debt after first mint" 10100000 "$BANK.DebtOf(address(\"$BOBADDR\"))"
eqv "reserve holds the whole fee while no shares exist" 100000 "$BANK.ReserveWusd()"
eqv "supply after first mint" 10100000 "$BANK.TotalSupply()"
call demo-bob "$BANK" DepositWUSD 1000000
eqv "bob shares" 1000000 "$BANK.SaverSharesOf(address(\"$BOBADDR\"))"
call_send demo-bob "$BANK" Mint 1000000000ugnot 5000000
eqv "bob debt after repeat mint (10.1 + 5.05)" 15150000 "$BANK.DebtOf(address(\"$BOBADDR\"))"
eqv "pool WUSD after 90 percent fee cut" 1045000 "$BANK.PoolWusd()"
eqv "reserve WUSD after repeat mint" 105000 "$BANK.ReserveWusd()"
eqv "supply equals all minted minus nothing burned" 15150000 "$BANK.TotalSupply()"

echo; echo "=== 7. caps and coin guards refuse (FV3 included) ==="
sim_refuse "per-position cap on a 1000 WUSD request" "per-position cap" demo-bob "$BANK" Mint -send 1ugnot 1000000000
sim_refuse "pause with attached coins" "takes no coins" alice "$BANK" Pause -send 1000000ugnot true
eqbool "the refused pause set nothing" false "$BANK.Paused()"

echo; echo "=== 8. short pause matrix: new risk stops, exits stay open ==="
call alice "$BANK" Pause true
eqbool "paused" true "$BANK.Paused()"
sim_refuse "mint while paused" "paused" demo-bob "$BANK" Mint -send 100000000ugnot 1000000
call demo-bob "$BANK" Repay 50000
eqv "debt after paused repay" 15100000 "$BANK.DebtOf(address(\"$BOBADDR\"))"
call alice "$BANK" Pause false
eqbool "unpaused" false "$BANK.Paused()"

echo; echo "=== 9. D2 live: split fresh pair refuses atomically, then self-heals ==="
echo "-- shorten the staleness window through the oracle's own admin SetConfig"
call alice "$ORACLE" SetConfig 20 1000 2
echo "-- pump 22 blocks so the published median goes stale (window is 20)"
for i in $(seq 1 22); do send_tx alice "$KU" 1ugnot >/dev/null; done
echo "-- every source is stale now: GetPrice refuses with its no-quorum message"
gp=$(gnokey query "vm/qeval" -remote "$RPC" -data "$ORACLE.GetPrice(\"GNOT\")" 2>&1)
echo "  [GetPrice after pump] $(printf '%s' "$gp" | tr '\n' ' ' | head -c 220)"
expect_in "GetPrice refuses with no fresh sources" "not enough fresh sources" "$gp"
echo "-- kucoin returns at 45000, kraken disagrees at 90000: both stored (O23 stand-aside), no publish"
call feeder-kucoin "$ORACLE" SubmitPrice kucoin GNOT 45000
call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT 90000
gs=$(gnokey query "vm/qeval" -remote "$RPC" -data "$ORACLE.GetSources(\"GNOT\")" 2>&1)
expect_in "two fresh sources at the raw precheck" "fresh=2/3" "$gs"
gp=$(gnokey query "vm/qeval" -remote "$RPC" -data "$ORACLE.GetPrice(\"GNOT\")" 2>&1)
echo "  [GetPrice during split] $(printf '%s' "$gp" | tr '\n' ' ' | head -c 220)"
expect_in "GetPrice still refuses the split pair" "stale" "$gp"
page=$(gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1)
expect_in "bank dashboard still renders OPEN" "status:       OPEN" "$page"
echo "-- every price-dependent entry refuses with the ORACLE's stale message,"
echo "--   and NOT with the bank's frozen message: that is D2 live (precheck passed,"
echo "--   the GetPrice call is the trust anchor, the refusal aborts the whole tx)"
mintsim=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$BANK" -func Mint -send 10000000ugnot -args 1000000 \
  -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC -simulate only -insecure-password-stdin demo-bob 2>&1)
expect_in "mint refuses on the oracle stale message" "stale" "$mintsim"
expect_absent "the bank frozen-feed gate did not fire (precheck saw fresh=2)" "frozen" "$mintsim"
sim_refuse "remove collateral during split feed" "stale" demo-bob "$BANK" RemoveCollateral 1000000
sim_refuse "liquidate during split feed" "stale" alice "$BANK" Liquidate "$BOBADDR" 1
sim_refuse "gnot repay during split feed" "stale" demo-bob "$BANK" RepayWithGNOT -send 1000000ugnot
eqv "bob debt untouched by the refusals" 15100000 "$BANK.DebtOf(address(\"$BOBADDR\"))"
eqv "bob collateral untouched by the refusals" 2000000000 "$BANK.CollateralOf(address(\"$BOBADDR\"))"
echo "-- the price-free exit stays open during the split feed"
call demo-bob "$BANK" Repay 100000
eqv "debt after split-feed repay" 15000000 "$BANK.DebtOf(address(\"$BOBADDR\"))"
echo "-- self-heal: kraken rejoins 45000, the consistent pair republishes, no admin action"
call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT 45000
gp=$(gnokey query "vm/qeval" -remote "$RPC" -data "$ORACLE.GetPrice(\"GNOT\")" 2>&1)
echo "  [GetPrice after heal] $(printf '%s' "$gp" | tr '\n' ' ' | head -c 220)"
expect_in "GetPrice answers 45000 again" "45000" "$gp"
call_send alice "$BANK" Mint 1000000000ugnot 1000000
eqv "alice debt after the heal" 1010000 "$BANK.DebtOf(address(\"$ALICEADDR\"))"
echo "-- restore the production configuration"
call alice "$ORACLE" SetConfig 300 1000 2
cfg=$(gnokey query "vm/qeval" -remote "$RPC" -data "$ORACLE.Config()" 2>&1)
expect_in "oracle config restored to 300 blocks" "(300 int64)" "$cfg"

echo; echo "=== 10. custody reconciliation and final dashboard ==="
poolq=$(gnokey query "vm/qeval" -remote "$RPC" -data "$BANK.PoolAddress()" 2>&1)
POOLADDR=$(grep -oE 'g1[a-z0-9]{38}' <<<"$poolq" | head -1)
echo "pool address: $POOLADDR"
bal=$(gnokey query "bank/balances/$POOLADDR" -remote "$RPC" 2>&1)
echo "  [pool balance] $(printf '%s' "$bal" | tr '\n' ' ')"
expect_in "pool GNOT custody equals booked collateral (2000 bob + 1000 alice)" "3000000000ugnot" "$bal"
eqv "supply after everything" 16010000 "$BANK.TotalSupply()"
eqv "reserve GNOT stays zero (no liquidations, no dust)" 0 "$BANK.ReserveGnot()"
page=$(gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1)
printf '%s\n' "$page" | head -24 | sed 's/^/   /'
expect_in "status OPEN" "status:       OPEN" "$page"
expect_in "total debt 16.01" "total debt:        16.010000 WUSD" "$page"
expect_in "pool 1.054" "pool WUSD:         1.054000 WUSD" "$page"
expect_in "reserve WUSD 0.106" "reserve WUSD:      0.106000 WUSD" "$page"
expect_in "shares 1000000" "savings shares:    1000000" "$page"
expect_in "bad debt zero" "bad debt:          0.000000 WUSD" "$page"
expect_in "collateral held 3000" "collateral held:   3000.000000 GNOT" "$page"
expect_in "supply 16.01" "WUSD in existence: 16.010000 WUSD" "$page"

echo; echo "=== 11. result ==="
if [ "$FAILS" = 0 ]; then echo "OK! bank v2 step 8 proven on gnodev: repeat-mint ceiling accounting exact, caps enforced, pause refuses coins, split fresh pair refused atomically with the oracle stale message and self-healed"; else echo "$FAILS checks failed"; fi
echo REHEARSAL_DONE
} 2>&1 | tee "$RUNS/bank_v2_step8_gnodev.log"
