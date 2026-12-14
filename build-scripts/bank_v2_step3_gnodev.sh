#!/usr/bin/env bash
# Bank v2 Step 3 gnodev rehearsal: deploy cdpmath and bank/v2 on a fresh local
# chain, then prove the empty dashboard renders. Success prints "OK!".
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
CDPMATH="gno.land/p/$NS/waag/cdpmath/v0"
BANK="gno.land/r/$NS/waag/bank/v2"
RUNS="/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs"
REPO="/mnt/c/Users/USER/weighhouse-mainnet/gfeed"
FAILS=0

{
trap 'pkill -f "gnodev local" 2>/dev/null' EXIT
echo "=== bank v2 step 3 gnodev rehearsal: $(date '+%F %T %z') ==="

echo; echo "=== 0. unit gates (fmt, lint, tests) ==="
cd "$REPO/contracts/r/bank/v2" || exit 1
echo "-- gno fmt -diff (must be empty)"
/home/user_realz/.gno/bin/gno fmt -diff . 2>&1; echo "FMT_EXIT=$?"
echo "-- gno lint (must be quiet)"
/home/user_realz/.gno/bin/gno lint . 2>&1; echo "LINT_EXIT=$?"
echo "-- gno test (must be ok)"
/home/user_realz/.gno/bin/gno test . 2>&1 | tail -3; echo "TEST_EXIT=$?"
cd "$HOME" || exit 1

echo; echo "=== 1. start gnodev (fresh chain) ==="
pkill -f "gnodev local" 2>/dev/null; sleep 1
cd "$HOME" || exit 1
nohup gnodev local -no-watch > "$RUNS/bank_v2_gnodev_node.log" 2>&1 &
echo "gnodev pid $!"

echo; echo "=== 2. readiness probe ==="
ready=0
for i in $(seq 1 120); do
  out=$(gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1)
  if ! printf '%s' "$out" | grep -qE "502|connection refused|proxy error|i/o timeout"; then
    ready=1; echo "node ready after ~${i}s"; break
  fi
  sleep 1
done
[ "$ready" = 1 ] || { echo "FATAL: node never became ready"; tail -20 "$RUNS/bank_v2_gnodev_node.log"; exit 1; }

addpkg_one() { # pkgpath pkgdir fallback-gw
  local pp="$1" pd="$2" fb="$3" out gw fee attempt
  gw="$fb"; fee=$(( gw / 40 ))
  for attempt in 1 2; do
    echo "-- addpkg $pp attempt $attempt (gas-wanted $gw, fee ${fee}ugnot)"
    out=$(printf '%s\n' "$PW" | gnokey maketx addpkg -pkgpath "$pp" -pkgdir "$pd" \
      -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
      -chainid $CHAINID -remote $RPC -insecure-password-stdin alice 2>&1)
    grep -E "OK!|HEIGHT|Error|Data:" <<<"$out" | head -4 | sed 's/^/   tx: /'
    if grep -q "OK!" <<<"$out"; then
      sleep 2
      return 0
    fi
    if grep -q "already exists" <<<"$out"; then
      echo "   package already exists, continuing"
      return 0
    fi
    sleep 3
  done
  echo "FATAL: deploy failed: $pp"; tail -15 <<<"$out"; exit 1
}

echo; echo "=== 3. deploy cdpmath and bank/v2 ==="
addpkg_one "$CDPMATH" "$REPO/contracts/p/cdpmath/v0" 90000000
addpkg_one "$BANK" "$REPO/contracts/r/bank/v2" 400000000

echo; echo "=== 4. empty dashboard render ==="
page=$(gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1)
printf '%s\n' "$page" | head -25
check() { if grep -qF "$2" <<<"$page"; then echo "  PASS: $1"; else echo "  FAIL: $1 (missing: $2)"; FAILS=$((FAILS+1)); fi; }
check "dashboard title" "# weighhouse bank v2"
check "status open" "status:       OPEN"
check "zero supply" "WUSD in existence: 0.000000 WUSD"
check "no positions" "(no open positions)"
check "fixed parameters disclosed" "parameters:   fixed at deploy; no setter"

echo; echo "=== 5. pause key view ==="
admin=$(gnokey query "vm/qeval" -remote "$RPC" -data "$BANK.Admin()" 2>&1)
echo "$admin" | head -3
paused=$(gnokey query "vm/qeval" -remote "$RPC" -data "$BANK.Paused()" 2>&1)
echo "$paused" | head -3
grep -qF "g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh" <<<"$admin" || { echo "  FAIL: admin view"; FAILS=$((FAILS+1)); }
grep -qF "false" <<<"$paused" || { echo "  FAIL: paused view"; FAILS=$((FAILS+1)); }

echo; echo "=== 6. result ==="
if [ "$FAILS" = 0 ]; then echo "OK! bank v2 deployed on gnodev and renders empty"; else echo "$FAILS checks failed"; fi
echo REHEARSAL_DONE
} 2>&1 | tee "$RUNS/bank_v2_step3_gnodev.log"
