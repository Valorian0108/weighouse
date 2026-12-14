#!/usr/bin/env bash
# Bank v2 Step 9: capture real render and qeval fixtures for the app's v2
# parsers from a fresh gnodev chain. Three render states (empty, active,
# paused) plus PoolSnapshot and bob's five per-user views. The fixtures are
# committed under app/qa/fixtures/; the node log stays untracked like the
# other step node logs. Every fixture value is checked against the exact
# accounting proven in the Step 8 rehearsal before it is accepted.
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
GW=30000000; GF=3000000ugnot
RUNS="/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs"
REPO="/mnt/c/Users/USER/weighhouse-mainnet/gfeed"
FIX="/mnt/c/Users/USER/weighhouse-mainnet/app/qa/fixtures"
FAILS=0
mkdir -p "$FIX"

{
trap 'pkill -f "gnodev local" 2>/dev/null' EXIT
echo "=== bank v2 step 9 fixture capture: $(date '+%F %T %z') ==="

echo; echo "=== 1. start gnodev (fresh chain) ==="
pkill -f "gnodev local" 2>/dev/null; sleep 1
nohup gnodev local -no-watch > "$RUNS/bank_v2_step9_node.log" 2>&1 &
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

call() { # signer pkgpath func args...
  local signer="$1" pkg="$2" func="$3"; shift 3
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local real
  real=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [sim] $(grep -E 'OK!|GAS USED|Error|error' <<<"$real" | head -2 | tr '\n' ' ')"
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
  local real
  real=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" -send "$coins" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -simulate only -insecure-password-stdin "$signer" 2>&1)
  echo "  [sim -send $coins] $(grep -E 'OK!|GAS USED|Error|error' <<<"$real" | head -2 | tr '\n' ' ')"
  real=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" -send "$coins" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  echo "  [tx  -send $coins] $(grep -E 'OK!|HEIGHT|Error|error' <<<"$real" | head -3 | tr '\n' ' ')"
  if grep -q "OK!" <<<"$real"; then sleep 1; return 0
  else echo "  CALL_SEND FAILED: $signer $func"; tail -15 <<<"$real"; FAILS=$((FAILS+1)); return 1; fi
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

expect_in() { if grep -qF "$2" <<<"$3"; then echo "  PASS: $1"; else echo "  FAIL: $1 (missing: $2)"; FAILS=$((FAILS+1)); fi }

# gnokey wraps query payloads as "height: N" then "data: <first line>" then
# the remaining payload lines verbatim. The browser sees only the payload
# (atob of ResponseBase.Data), so the fixtures must be the stripped payload.
strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
qrender_raw() { gnokey query "vm/qrender" -remote "$RPC" -data "$1" 2>&1 | strip_query; }
qeval_raw() { gnokey query "vm/qeval" -remote "$RPC" -data "$1" 2>&1 | strip_query; }

echo; echo "=== 3. fund feeders and demo-bob ==="
BOBADDR=$(gnokey list 2>/dev/null | awk -v k="demo-bob" '$2==k {for(i=1;i<=NF;i++) if($i=="addr:") print $(i+1)}' | head -1)
echo "demo-bob address: $BOBADDR"
[ -n "$BOBADDR" ] || { echo "FATAL: demo-bob key missing"; exit 1; }
send_tx alice "$KU" 20000000ugnot
send_tx alice "$KR" 20000000ugnot
send_tx alice "$CG" 20000000ugnot
send_tx alice "$BOBADDR" 1200000000ugnot

echo; echo "=== 4. oracle at 0.045 ==="
call alice "$ORACLE" RegisterSource coingecko GNOT $CG
call alice "$ORACLE" RegisterSource kraken GNOT $KR
call alice "$ORACLE" RegisterSource kucoin GNOT $KU
call feeder-kucoin "$ORACLE" SubmitPrice kucoin GNOT 45000
call feeder-kraken "$ORACLE" SubmitPrice kraken GNOT 45000

echo; echo "=== 5. deploy cdpmath and bank/v2 ==="
addpkg_one "$CDPMATH" "$REPO/contracts/p/cdpmath/v0" 90000000
addpkg_one "$BANK" "$REPO/contracts/r/bank/v2" 400000000

echo; echo "=== 6. fixture: empty bank ==="
E=$(qrender_raw "$BANK:")
printf '%s\n' "$E" > "$FIX/gnodev-bank-v2-empty.txt"
expect_in "empty fixture: title" "# weighhouse bank v2" "$E"
expect_in "empty fixture: OPEN" "status:       OPEN" "$E"
expect_in "empty fixture: no positions" "(no open positions)" "$E"
expect_in "empty fixture: zero debt" "total debt:        0.000000 WUSD" "$E"
expect_in "empty fixture: zero shares" "savings shares:    0" "$E"

echo; echo "=== 7. bob mints 10 WUSD against 1000 GNOT, saves 1 ==="
call_send demo-bob "$BANK" Mint 1000000000ugnot 10000000
call demo-bob "$BANK" DepositWUSD 1000000

echo; echo "=== 8. fixture: active bank ==="
A=$(qrender_raw "$BANK:")
printf '%s\n' "$A" > "$FIX/gnodev-bank-v2-active.txt"
expect_in "active fixture: total debt 10.1" "total debt:        10.100000 WUSD" "$A"
expect_in "active fixture: pool 1" "pool WUSD:         1.000000 WUSD" "$A"
expect_in "active fixture: shares 1000000" "savings shares:    1000000" "$A"
expect_in "active fixture: reserve 0.1" "reserve WUSD:      0.100000 WUSD" "$A"
expect_in "active fixture: reserve GNOT zero" "reserve GNOT:      0.000000 GNOT" "$A"
expect_in "active fixture: collateral 1000" "collateral held:   1000.000000 GNOT" "$A"
expect_in "active fixture: existence 10.1" "WUSD in existence: 10.100000 WUSD" "$A"
expect_in "active fixture: bob row" "| $BOBADDR | 1000.000000 GNOT | 10.100000 WUSD |" "$A"

echo; echo "=== 9. fixtures: qeval views ==="
S=$(qeval_raw "$BANK.PoolSnapshot()")
printf '%s\n' "$S" > "$FIX/gnodev-bank-v2-qeval-snapshot.txt"
expect_in "snapshot: collateral 1000000000" "(1000000000 int64)" "$S"
expect_in "snapshot: debt 10100000" "(10100000 int64)" "$S"
expect_in "snapshot: pool 1000000" "(1000000 int64)" "$S"
expect_in "snapshot: reserve 100000" "(100000 int64)" "$S"
expect_in "snapshot: not paused" "(false bool)" "$S"
{
  qeval_raw "$BANK.DebtOf(address(\"$BOBADDR\"))"
  qeval_raw "$BANK.CollateralOf(address(\"$BOBADDR\"))"
  qeval_raw "$BANK.SaverSharesOf(address(\"$BOBADDR\"))"
  qeval_raw "$BANK.SavingsBalanceOf(address(\"$BOBADDR\"))"
  qeval_raw "$BANK.BalanceOf(address(\"$BOBADDR\"))"
} > "$FIX/gnodev-bank-v2-qeval-bob.txt"
B=$(cat "$FIX/gnodev-bank-v2-qeval-bob.txt")
blines=$(wc -l < "$FIX/gnodev-bank-v2-qeval-bob.txt" | tr -d ' ')
if [ "$blines" = 5 ]; then echo "  PASS: bob views file has 5 lines"; else echo "  FAIL: bob views file has $blines lines"; FAILS=$((FAILS+1)); fi
expect_in "bob debt view" "(10100000 int64)" "$B"
expect_in "bob collateral view" "(1000000000 int64)" "$B"
expect_in "bob savings view" "(1000000 int64)" "$B"
expect_in "bob wusd view (10 minted - 1 saved)" "(9000000 int64)" "$B"

echo; echo "=== 10. fixture: paused bank ==="
call alice "$BANK" Pause true
P=$(qrender_raw "$BANK:")
printf '%s\n' "$P" > "$FIX/gnodev-bank-v2-paused.txt"
expect_in "paused fixture: PAUSED line" "status:       PAUSED (new risk stopped; repay and savings stay open)" "$P"
expect_in "paused fixture: totals unchanged" "total debt:        10.100000 WUSD" "$P"
call alice "$BANK" Pause false
U=$(qrender_raw "$BANK:")
expect_in "unpaused again" "status:       OPEN" "$U"

echo; echo "=== 11. result ==="
ls -la "$FIX" | grep bank-v2
if [ "$FAILS" = 0 ]; then echo "OK! bank v2 step 9 fixtures captured: empty, active and paused renders plus PoolSnapshot and bob's five views, every value exact"; else echo "$FAILS checks failed"; fi
echo FIXTURES_DONE
} 2>&1 | tee "$RUNS/bank_v2_step9_fixtures.log"
