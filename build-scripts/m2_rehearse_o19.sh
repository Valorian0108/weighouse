#!/usr/bin/env bash
# O19 live-attack rehearsal v2. Node is ALREADY running (fresh chain).
# Strict: every tx must print OK! or the script dies; renders are asserted.
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/oracle/v0"
KU=g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
KR=g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
CG=g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw
GW=30000000; GF=3000000ugnot
FAILS=0

echo "########## 0. real readiness probe (gnokey query, not /status) ##########"
ready=0
for i in $(seq 1 60); do
  out=$(gnokey query "vm/qrender" -remote "$RPC" -data "gno.land/r/does/not/exist:" 2>&1)
  if ! printf '%s' "$out" | grep -qE "502|connection refused|i/o timeout"; then
    ready=1; echo "node truly ready after ${i}s (probe answer: $(printf '%s' "$out" | head -1))"; break
  fi
  sleep 1
done
[ "$ready" = 1 ] || { echo "FATAL: node never became ready"; tail -20 /tmp/gnodev.log; exit 1; }

echo; echo "########## 1. deploy fixed feedmath + oracle ##########"
D="/mnt/c/Users/USER/computing  logic/gfeed/scripts/deploy.sh"
sed -i 's/\r$//' "$D"
dep=$(bash "$D" local deploy 2>&1)
printf '%s\n' "$dep" | grep -E "SKIP|DEPLOY|OK!|HEIGHT|TX HASH|Error|Data:" | head -14
printf '%s\n' "$dep" | grep -q "deploy.sh done" || { echo "FATAL: deploy failed"; exit 1; }
# gnodev lazy-load quirk: first touch of avl can spoil the FIRST addpkg simulate.
# Verify the oracle realm really answers renders now:
probe=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
if printf '%s' "$probe" | grep -q "502\|does not exist\|unknown"; then
  echo "-- oracle not queryable yet, second deploy attempt (lazy-load warmup) --"
  bash "$D" local deploy 2>&1 | grep -E "SKIP|DEPLOY|OK!|Error" | head -8
fi

# strict call: MUST succeed (tx OK!) or the run dies with the real output
call() {
  local signer="$1" func="$2"; shift 2
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local out
  out=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$ORACLE" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  printf '%s\n' "$out" | grep -E "OK!|HEIGHT|TX HASH|Error|Data:" | head -4
  if ! printf '%s\n' "$out" | grep -q "OK!"; then
    echo "FATAL: $func($*) from $signer did NOT succeed. Full output:"
    printf '%s\n' "$out" | tail -15
    exit 1
  fi
}

# render + assert: every listed substring must appear
render_assert() {
  local label="$1"; shift
  local r
  r=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
  echo "--- render after: $label ---"
  printf '%s\n' "$r" | sed -n '1,32p'
  for want in "$@"; do
    if printf '%s\n' "$r" | grep -qF "$want"; then
      echo "PASS: render contains '$want'"
    else
      echo "FAIL: render MISSING '$want'"; FAILS=$((FAILS+1))
    fi
  done
}

echo; echo "########## 2. register the 3 sources (admin=alice) ##########"
call alice RegisterSource coingecko GNOT $CG
call alice RegisterSource kraken GNOT $KR
call alice RegisterSource kucoin GNOT $KU

echo; echo "########## 3. ATTACK step 1: compromised coingecko submits 99200 FIRST ##########"
call feeder-coingecko SubmitPrice coingecko GNOT 99200
render_assert "wild lone price" "\$0.099200" "none yet"

echo; echo "########## 4. ATTACK step 2: honest kucoin 48900 -> must FREEZE (no 74050!) ##########"
call feeder-kucoin SubmitPrice kucoin GNOT 48900
render_assert "wild+honest pair" "0 consistent" "OUTLIER" "REFUSING"

echo; echo "########## 5. ATTACK step 3: honest kraken 49050 -> honest median 48975 publishes ##########"
call feeder-kraken SubmitPrice kraken GNOT 49050
render_assert "honest cluster wins" "\$0.048975" "ANSWERING" "OUTLIER"

echo; echo "########## 6. ATTACK step 4: attacker retries 99200 -> guard rejects, median holds ##########"
call feeder-coingecko SubmitPrice coingecko GNOT 99200
render_assert "attack repelled" "\$0.048975" "1 (last 102.55% off)"

echo; echo "########## 7. honest operation resumes: coingecko key submits a HONEST price ##########"
call feeder-coingecko SubmitPrice coingecko GNOT 49100
render_assert "self-healed" "\$0.049" "3 consistent" "ANSWERING"

echo; echo "############ RESULT ############"
if [ "$FAILS" = 0 ]; then echo "ALL RENDER ASSERTIONS PASSED"; else echo "$FAILS RENDER ASSERTIONS FAILED"; fi
exit "$FAILS"
