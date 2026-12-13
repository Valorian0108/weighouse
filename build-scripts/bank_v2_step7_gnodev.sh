#!/usr/bin/env bash
# Bank v2 Step 7 gnodev rehearsal: one owner pause key that stops new risk
# only, with every gate exercised live and every call simulated first.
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
echo "=== bank v2 step 7 gnodev rehearsal: $(date '+%F %T %z') ==="

echo; echo "=== 0. unit gates (fmt, lint, tests) ==="
cd "$REPO/contracts/r/bank/v2" || exit 1
/home/user_realz/.gno/bin/gno fmt -diff . 2>&1; echo "FMT_EXIT=$?"
/home/user_realz/.gno/bin/gno lint . 2>&1; echo "LINT_EXIT=$?"
/home/user_realz/.gno/bin/gno test . 2>&1 | tail -3; echo "TEST_EXIT=$?"
cd "$HOME" || exit 1

echo; echo "=== 1. start gnodev (fresh chain) ==="
pkill -f "gnodev local" 2>/dev/null; sleep 1
nohup gnodev local -no-watch > "$RUNS/bank_v2_step7_node.log" 2>&1 &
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
send_tx alice "$BOBADDR" 1100000000ugnot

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

sim_refuse() { # label needle signer pkgpath func [coins] args...
  local label="$1" needle="$2" signer="$3" pkg="$4" func="$5"; shift 5
  local coins=""; if [ "${1:-}" = "-send" ]; then coins="$2"; shift 2; fi
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local sim
  sim=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" \
    ${coins:+-send "$coins"} $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [$label] $(grep -E 'GAS USED|Error|error|paused|frozen|admin|healthy' <<<"$sim" | head -3 | tr '\n' ' ')"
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

echo; echo "=== 4. oracle at 0.045 ==="
call alice "$ORACLE" RegisterSource coingecko GNOT $CG
call alice "$ORACLE" RegisterSource kraken GNOT $KR
call alice "$ORACLE" RegisterSource kucoin GNOT $KU
call feeder-kucoin "$ORACLE" SubmitPrice kucoin GNOT 45000
call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT 45000

echo; echo "=== 5. deploy cdpmath and bank/v2 ==="
addpkg_one "$CDPMATH" "$REPO/contracts/p/cdpmath/v0" 90000000
addpkg_one "$BANK" "$REPO/contracts/r/bank/v2" 400000000

echo; echo "=== 6. bob mints 10 WUSD against 1,000 GNOT; alice 1 WUSD; bob saves 1 WUSD ==="
call_send demo-bob "$BANK" Mint 1000000000ugnot 10000000
call_send alice "$BANK" Mint 1000000000ugnot 1000000
call demo-bob "$BANK" DepositWUSD 1000000
eqv "bob debt" 10100000 "$BANK.DebtOf(address(\"$BOBADDR\"))"
eqv "reserve before pause" 110000 "$BANK.ReserveWusd()"
eqv "bob shares" 1000000 "$BANK.SaverSharesOf(address(\"$BOBADDR\"))"

echo; echo "=== 7. the owner pauses; the dashboard says PAUSED ==="
call alice "$BANK" Pause true
page=$(gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1)
expect_in "status PAUSED" "status:       PAUSED (new risk stopped; repay and savings stay open)" "$page"
eqbool "Paused view" true "$BANK.Paused()"

echo; echo "=== 8. new risk refused: mint, remove, liquidation, and a non-owner pause ==="
sim_refuse "mint while paused" "paused" demo-bob "$BANK" Mint -send 10000000ugnot 1000000
sim_refuse "remove while paused" "paused" demo-bob "$BANK" RemoveCollateral 10000000
sim_refuse "liquidate while paused" "paused" alice "$BANK" Liquidate "$BOBADDR" 1
sim_refuse "bob cannot pause" "not the admin" demo-bob "$BANK" Pause false
eqbool "paused still set after bob's try" true "$BANK.Paused()"

echo; echo "=== 9. exits and savings stay open while paused ==="
call demo-bob "$BANK" Repay 100000
eqv "debt after paused WUSD repay" 10000000 "$BANK.DebtOf(address(\"$BOBADDR\"))"
call_send demo-bob "$BANK" AddCollateral 10000000ugnot
eqv "collateral after paused add" 1010000000 "$BANK.CollateralOf(address(\"$BOBADDR\"))"
call demo-bob "$BANK" DepositWUSD 1000000
call demo-bob "$BANK" WithdrawWUSD 40000
eqv "bob shares after paused save" 1960000 "$BANK.SaverSharesOf(address(\"$BOBADDR\"))"
call_send demo-bob "$BANK" RepayWithGNOT 1000000ugnot
eqv "debt after paused GNOT repay" 9955000 "$BANK.DebtOf(address(\"$BOBADDR\"))"
eqv "reserve after paused GNOT repay" 65000 "$BANK.ReserveWusd()"

echo; echo "=== 10. the owner unpauses; new risk is open again ==="
call alice "$BANK" Pause false
eqbool "Paused view after unpause" false "$BANK.Paused()"
page=$(gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1)
expect_in "status OPEN" "status:       OPEN" "$page"

echo; echo "=== 11. final dashboard ==="
printf '%s\n' "$page" | head -24 | sed 's/^/   /'
expect_in "total debt 10.965" "total debt:        10.965000 WUSD" "$page"
expect_in "pool 1.96" "pool WUSD:         1.960000 WUSD" "$page"
expect_in "shares 1960000" "savings shares:    1960000" "$page"
expect_in "reserve WUSD 0.065" "reserve WUSD:      0.065000 WUSD" "$page"
expect_in "reserve GNOT 1" "reserve GNOT:      1.000000 GNOT" "$page"
expect_in "collateral 2010" "collateral held:   2010.000000 GNOT" "$page"
expect_in "supply 10.965" "WUSD in existence: 10.965000 WUSD" "$page"
expect_in "bob collateral row" "1010.000000 GNOT" "$page"
expect_in "bob debt row" "9.955000 WUSD" "$page"

echo; echo "=== 12. result ==="
if [ "$FAILS" = 0 ]; then echo "OK! bank v2 pause proven on gnodev: new risk stopped, every exit and savings open, non-owner refused"; else echo "$FAILS checks failed"; fi
echo REHEARSAL_DONE
} 2>&1 | tee "$RUNS/bank_v2_step7_gnodev.log"
