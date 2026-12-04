#!/usr/bin/env bash
# m5_staleness_demo.sh — the LAST M5 exit item: staleness + frozen-feed
# demonstrated on live Onyx with real tx hashes. Owner-approved window.
#
# Timeline: stop run-1 feeder (graded evidence untouched) -> wait until the
# published median is >300 blocks old -> capture oracle REFUSING + demo
# FEED FROZEN + a Deposit that REVERTS on chain + Withdraw-while-frozen
# (always allowed) -> restart feeder as run 2 -> capture recovery
# (ANSWERING again, Deposit succeeds, dashboard live).
# Receipt: gfeed-runs/m5_onyx_staleness_demo.log
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v0"
DEMO="gno.land/r/$NS/waag/demo/v0"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
PIDF1="$RUNS/m5_onyx_run1.pid"
LOG2="$RUNS/m5_onyx_run2.log"
PIDF2="$RUNS/m5_onyx_run2.pid"
BOBKEY="demo-bob"
STALE_BLOCKS=300
SAFETY=20

step() { echo ""; echo "================ $* ================"; date '+%F %T %z'; }
render() { gnokey query "vm/qrender" -remote "$RPC" -data "$1:${2:-}" 2>&1; }
chainheight() { curl -s "$RPC/status" | grep -oE '"latest_block_height": "[0-9]+"' | grep -oE '[0-9]+' | head -1; }
balance() { gnokey query "bank/balances/$1" -remote "$RPC" 2>&1 | grep -E 'data:' || true; }

_run_signed() {
  local attempt out
  for attempt in 1 2 3 4 5 6; do
    out="$(printf '%s\n' "$PW" | "$@" 2>&1 || true)"
    if ! grep -q "resource temporarily unavailable" <<<"$out"; then printf '%s\n' "$out"; return 0; fi
    echo "   (keybase DB busy; retry $attempt in 3s)" >&2; sleep 3
  done
  printf '%s\n' "$out"; return 1
}

_suggested() {
  local s
  s="$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$1" | grep -oE '[0-9]+$' || true)"
  if [ -z "$s" ]; then s="$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$1" | grep -oE '[0-9]+$' || true)"; fi
  echo "$s"
}

fee_for_gw() { echo $(( $1 * 125 / 100000 )); }

call_tx() { # key pkgpath func args...  (simulate first; require OK!)
  local key="$1" pkg="$2" fn="$3"; shift 3
  local args=() a simout suggested gw fee out
  for a in "$@"; do args+=(-args "$a"); done
  simout="$(_run_signed gnokey maketx call -pkgpath "$pkg" -func "$fn" "${args[@]}" \
    -gas-fee 25000ugnot -gas-wanted 20000000 -simulate only \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  suggested="$(_suggested "$simout")"
  if [ -z "$suggested" ]; then echo "!! SIMULATE FAILED for $fn:"; echo "$simout"; exit 1; fi
  gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
  echo "   sim: $(grep -E 'GAS USED' <<<"$simout" | head -1 | sed 's/^ *//')  -> gw $gw fee ${fee}ugnot"
  out="$(_run_signed gnokey maketx call -pkgpath "$pkg" -func "$fn" "${args[@]}" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  grep -E "OK!|HEIGHT:|TX HASH:|STORAGE FEE:|EVENTS:|Error|Data:" <<<"$out" | cut -c1-400 | head -14
  if ! grep -q "OK!" <<<"$out"; then echo "!! $fn BROADCAST FAILED:"; echo "$out"; exit 1; fi
}

step "T0. STOP run-1 feeder (graded evidence stays untouched)"
PID1="$(tr -d '\r' < "$PIDF1")"
echo "run1 pid: $PID1"
ps -o pid,etime,cmd -p "$PID1" 2>/dev/null || echo "(already gone?)"
kill "$PID1" 2>/dev/null || true
sleep 3
if ps -p "$PID1" >/dev/null 2>&1; then echo "SIGTERM ignored, SIGKILL"; kill -9 "$PID1" 2>/dev/null || true; sleep 2; fi
ps -p "$PID1" >/dev/null 2>&1 && { echo "!! feeder still alive - aborting"; exit 1; } || echo "feeder stopped cleanly"
echo "--- run1 log final state (read-only) ---"
tail -2 "$RUNS/m5_onyx_run1.log"
echo "run1 total cycle lines: $(grep -cE 'feeder: .*cycle [0-9]+ \(' "$RUNS/m5_onyx_run1.log" || true)"

step "T1. record last published median + height"
R0="$(render "$ORACLE")"
printf '%s\n' "$R0" | head -14
H_PUB="$(grep -oE 'published at height [0-9]+' <<<"$R0" | grep -oE '[0-9]+' | head -1)"
H_NOW="$(chainheight)"
echo "H_PUB=$H_PUB  H_NOW=$H_NOW  age=$(( H_NOW - H_PUB ))"
if [ -z "$H_PUB" ]; then echo "!! no published median - aborting"; exit 1; fi
TARGET=$(( H_PUB + STALE_BLOCKS + SAFETY ))
echo "waiting for chain height $TARGET (staleness $STALE_BLOCKS + safety $SAFETY)"

step "T2. wait for the median to go stale (~5.7s/block, expect ~25-31 min)"
DEADLINE=$(( $(date +%s) + 3600 ))
while :; do
  H="$(chainheight || echo 0)"
  AGE=$(( H - H_PUB ))
  echo "$(date '+%T')  height=$H  median_age=$AGE / $(( STALE_BLOCKS + SAFETY ))"
  [ "$AGE" -ge $(( STALE_BLOCKS + SAFETY )) ] && break
  [ "$(date +%s)" -gt "$DEADLINE" ] && { echo "!! 60-min guard hit - aborting (feeder still stopped; restart manually)"; exit 1; }
  sleep 120
done

step "T3. FROZEN evidence: oracle render (expect stale/REFUSING)"
render "$ORACLE" | head -22

step "T4. FROZEN evidence: demo render (expect *** FEED FROZEN *** + reason)"
render "$DEMO"

step "T5. Deposit while FROZEN - simulate first (expect the revert reason)"
simout="$(_run_signed gnokey maketx call -pkgpath "$DEMO" -func Deposit -args 250000000 \
  -gas-fee 14616ugnot -gas-wanted 11693218 -simulate only \
  -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$BOBKEY")"
printf '%s\n' "$simout" | head -20

step "T6. Deposit while FROZEN - broadcast (expect the NODE to reject it: CheckTx runs the revert)"
# -simulate skip: gnokey's default simulate-then-broadcast would refuse
# client-side; we want the node's OWN rejection as the on-chain receipt.
out="$(_run_signed gnokey maketx call -pkgpath "$DEMO" -func Deposit -args 250000000 \
  -gas-fee 14616ugnot -gas-wanted 11693218 -simulate skip \
  -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$BOBKEY")"
printf '%s\n' "$out" | head -30
if grep -q "OK!" <<<"$out"; then echo "!! UNEXPECTED: Deposit SUCCEEDED while frozen - gate bug, aborting"; exit 1; fi
grep -qE "required sources fresh|feed unavailable" <<<"$out" \
  && echo ">> revert reason confirmed: deposits are frozen" \
  || echo ">> WARNING: no recognizable revert reason in output"

step "T7. Withdraw while FROZEN (alice) - must ALWAYS be allowed"
call_tx alice "$DEMO" Withdraw

step "T8. demo render after frozen withdraw (expect FROZEN banner, no positions)"
render "$DEMO" | head -25

step "T9. RESTART feeder as run 2 (fresh log, run1 artifacts untouched)"
: > "$LOG2"
GFEED_PASSWORD="$PW" nohup "$HOME/gfeed-feeder-onyx" \
  -interval 60s \
  -remote "$RPC" -chainid onyx-1 -pkgpath "$ORACLE" \
  -gas-wanted 9100000 -gas-fee 11375ugnot \
  >> "$LOG2" 2>&1 &
echo $! > "$PIDF2"
echo "run2 launched pid $(cat "$PIDF2"), log $LOG2"

step "T10. wait for recovery (oracle ANSWERING with a fresh median)"
for i in $(seq 1 20); do
  sleep 45
  RR="$(render "$ORACLE")"
  ST="$(grep -oE 'GetPrice status: +[A-Z]+' <<<"$RR" | awk '{print $NF}')"
  echo "$(date '+%T') poll $i: status=$ST"
  [ "$ST" = "ANSWERING" ] && break
done
if [ "${ST:-}" != "ANSWERING" ]; then echo "!! recovery did not complete in 15 min"; tail -5 "$LOG2"; exit 1; fi
echo "--- run2 log so far ---"
tail -3 "$LOG2"

step "T11. RECOVERY evidence: oracle + demo renders"
render "$ORACLE" | head -22
render "$DEMO" | head -16

step "T12. alice re-deposits 500 mock GNOT (must SUCCEED again)"
call_tx alice "$DEMO" Deposit 500000000

step "T13. final renders + balances"
render "$DEMO"
echo "alice:    $(balance "$NS")"
echo "demo-bob: $(balance g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d)"

echo ""
echo "== staleness demo COMPLETE: frozen revert + withdraw-while-frozen + recovery all on chain =="
