#!/usr/bin/env bash
# Bank v2 Step 9: bring up a local gnodev chain with the full stack for the
# browser QA pass of the app's v2 lane. Unlike the fixture script this LEAVES
# THE NODE RUNNING (no exit trap) so the dev server and the browser can read
# it while the QA driver works. Stop it afterwards with:
#   wsl -e bash -lc 'pkill -f "gnodev local"'
# State after this script: oracle at 0.045 USD/GNOT (two fresh feeders),
# bank v2 OPEN, demo-bob holds a 1000 GNOT / 10 WUSD position (HF 2.78) and
# 1 WUSD of savings, bob's wallet keeps ~190 GNOT.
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
FAILS=0

echo "=== bank v2 step 9 QA chain: $(date '+%F %T %z') ==="

echo; echo "=== 1. start gnodev (fresh chain, stays up) ==="
pkill -f "gnodev local" 2>/dev/null; sleep 1
nohup gnodev local -no-watch > "$RUNS/bank_v2_step9_qa_node.log" 2>&1 &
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
    -insecure-password-stdin "$signer" 2>&1)
  echo "  [tx] $(grep -E 'OK!|HEIGHT|Error|error' <<<"$real" | head -3 | tr '\n' ' ')"
  grep -q "OK!" <<<"$real" || { echo "  CALL FAILED: $signer $func"; tail -10 <<<"$real"; FAILS=$((FAILS+1)); }
  sleep 1
}

call_send() { # signer pkgpath func coins args...
  local signer="$1" pkg="$2" func="$3" coins="$4"; shift 4
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local real
  real=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" -send "$coins" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  echo "  [tx -send $coins] $(grep -E 'OK!|HEIGHT|Error|error' <<<"$real" | head -3 | tr '\n' ' ')"
  grep -q "OK!" <<<"$real" || { echo "  CALL_SEND FAILED: $signer $func"; tail -10 <<<"$real"; FAILS=$((FAILS+1)); }
  sleep 1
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

echo; echo "=== 6. bob mints 10 WUSD against 1000 GNOT, saves 1 ==="
call_send demo-bob "$BANK" Mint 1000000000ugnot 10000000
call demo-bob "$BANK" DepositWUSD 1000000

echo; echo "=== 7. verify the QA state ==="
strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
A=$(gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1 | strip_query)
printf '%s\n' "$A" | grep -E "status:|total debt:|pool WUSD:|collateral held:|^\| g1" || true
printf '%s\n' "$A" | grep -q "status:       OPEN" || { echo "FAIL: bank not OPEN"; FAILS=$((FAILS+1)); }
printf '%s\n' "$A" | grep -q "| $BOBADDR | 1000.000000 GNOT | 10.100000 WUSD |" || { echo "FAIL: bob row missing"; FAILS=$((FAILS+1)); }
echo "BOBADDR=$BOBADDR"
if [ "$FAILS" = 0 ]; then echo "OK! QA chain is up: oracle fresh at 45000, bank v2 OPEN, bob position 1000 GNOT / 10 WUSD, node stays running on $RPC"; else echo "$FAILS checks failed"; fi
echo QA_CHAIN_DONE
