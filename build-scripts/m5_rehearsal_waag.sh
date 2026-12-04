#!/usr/bin/env bash
# M5 rename rehearsal: full stack on the NEW waag pkgpaths (NAME GATE O13 cleared 2026-11-27).
# Exact clone of the proven m4_run3_launch.sh sequence, with SEPARATE evidence paths so the
# graded run-3 log/pids/bin are never touched (§13). Discipline #6: rehearse new paths on
# gnodev before any Onyx broadcast.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v0"
KU=g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
KR=g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
CG=g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw
GW=30000000; GF=3000000ugnot
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
BIN="$HOME/gfeed-feeder-rehearsal"
LOG="$RUNS/rehearsal_waag.log"
FAILS=0
mkdir -p "$RUNS"

echo "=== 0. repo state (rename edits expected uncommitted) ==="
cd "$REPO" || exit 1
git log --oneline -1
echo "dirty: $(git status --porcelain | wc -l)"

echo; echo "=== 1. start gnodev detached (fresh chain), log to PERSISTENT path ==="
pkill -f "gnodev local" 2>/dev/null; pkill -f gfeed-feeder 2>/dev/null; sleep 1
cd "$HOME" || exit 1
nohup gnodev local -no-watch > "$RUNS/gnodev_rehearsal.log" 2>&1 &
echo $! > "$RUNS/gnodev_rehearsal.pid"
echo "gnodev pid $(cat "$RUNS/gnodev_rehearsal.pid")"

echo; echo "=== 2. TRUE readiness probe (gnokey query, not /status; §13) ==="
ready=0
for i in $(seq 1 60); do
  out=$(gnokey query "vm/qrender" -remote "$RPC" -data "gno.land/r/does/not/exist:" 2>&1)
  if ! printf '%s' "$out" | grep -qE "502|connection refused|i/o timeout"; then
    ready=1; echo "node truly ready after ${i}s"; break
  fi
  sleep 1
done
[ "$ready" = 1 ] || { echo "FATAL: node never became ready"; tail -20 "$RUNS/gnodev_rehearsal.log"; exit 1; }
echo "alice funds on fresh chain: $(gnokey query bank/balances/$NS -remote "$RPC" 2>&1 | head -2 | tr '\n' ' ')"

echo; echo "=== 3. deploy feedmath + oracle at waag paths (idempotent deploy.sh, O16) ==="
D="$REPO/scripts/deploy.sh"
sed -i 's/\r$//' "$D"
dep=$(bash "$D" local deploy 2>&1)
printf '%s\n' "$dep" | grep -E "SKIP|DEPLOY|OK!|HEIGHT|Error|Data:" | head -14
printf '%s\n' "$dep" | grep -q "deploy.sh done" || { echo "FATAL: deploy failed"; printf '%s\n' "$dep" | tail -20; exit 1; }
probe=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
if printf '%s' "$probe" | grep -q "502\|does not exist\|unknown"; then
  echo "-- lazy-load warmup: second deploy attempt --"
  bash "$D" local deploy 2>&1 | grep -E "SKIP|DEPLOY|OK!|Error" | head -8
fi

call() {
  local signer="$1" func="$2"; shift 2
  local argstr=""; for a in "$@"; do argstr="$argstr -args $a"; done
  local out
  out=$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$ORACLE" -func "$func" $argstr \
    -gas-wanted $GW -gas-fee $GF -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin "$signer" 2>&1)
  printf '%s\n' "$out" | grep -E "OK!|HEIGHT|Error|Data:" | head -3
  if ! printf '%s\n' "$out" | grep -q "OK!"; then
    echo "FATAL: $func from $signer did NOT succeed. Full output:"; printf '%s\n' "$out" | tail -15; exit 1
  fi
}

echo; echo "=== 4. register the 3 sources (admin=alice) ==="
call alice RegisterSource coingecko GNOT $CG
call alice RegisterSource kraken GNOT $KR
call alice RegisterSource kucoin GNOT $KU
r=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1)
for want in coingecko kraken kucoin; do
  if printf '%s' "$r" | grep -q "$want"; then echo "PASS: render lists $want"; else echo "FAIL: $want missing from render"; FAILS=$((FAILS+1)); fi
done

echo; echo "=== 5. build feeder from HEAD to HOME (persistent, never /tmp) ==="
cd "$REPO/bot" || exit 1
go build -o "$BIN" ./cmd/feeder && echo "built $BIN" || { echo "BUILD FAILED"; exit 1; }

echo; echo "=== 6. live quote sweep (all 3 APIs must answer) ==="
go run ./cmd/quote 2>&1 | tail -8

echo; echo "=== 7. dry run (discipline: -simulate only before real tx) ==="
GFEED_PASSWORD="$PW" "$BIN" -once -simulate only 2>&1 | tail -3

echo; echo "=== 8. one REAL warm-up cycle, then launch the sustained rehearsal feeder ==="
GFEED_PASSWORD="$PW" "$BIN" -once 2>&1 | tail -3
rm -f "$LOG"
GFEED_PASSWORD="$PW" nohup "$BIN" >> "$LOG" 2>&1 &
echo $! > "$RUNS/feeder_rehearsal.pid"
sleep 2
pid=$(cat "$RUNS/feeder_rehearsal.pid")
echo "rehearsal feeder: pid $pid  alive: $(kill -0 $pid 2>/dev/null && echo YES || echo NO)"
echo "launch wall-clock: $(date '+%Y-%m-%d %H:%M:%S %z')"

echo; echo "=== 9. wait for cycle 1 HEALTHY (up to ~100s) ==="
for i in $(seq 1 50); do
  if grep -q 'cycle 1 ' "$LOG" 2>/dev/null; then break; fi
  sleep 2
done
grep 'start:' "$LOG" 2>/dev/null | tail -1
grep 'cycle 1 ' "$LOG" 2>/dev/null | tail -1 | cut -c1-200
if grep -q 'cycle 1 .*HEALTHY' "$LOG" 2>/dev/null; then echo "PASS: cycle 1 HEALTHY"
else echo "WARN: cycle 1 not (yet) HEALTHY:"; tail -5 "$LOG"; FAILS=$((FAILS+1)); fi

echo; echo "=== 10. socket check between cycles (fix signature: 0) ==="
sleep 3
echo "sockets held: $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"
ss -tanp 2>/dev/null | grep "pid=$pid," || echo "no ESTABLISHED connections held (correct)"

echo; echo "=== 11. dashboard at the NEW waag path ==="
gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1 | sed -n '2,14p'

echo; echo "############ REHEARSAL RESULT ############"
if [ "$FAILS" = 0 ]; then echo "WAAG REHEARSAL CLEAN: pid $pid, log $LOG"; else echo "$FAILS CHECKS FAILED — inspect above"; fi
echo REHEARSAL_DONE
