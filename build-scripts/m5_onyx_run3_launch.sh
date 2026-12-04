#!/usr/bin/env bash
# RUN 3 (graded): first sustained Onyx run with ALL THREE sources live AND the
# O23 self-heal guard (ledger O24) — feeder points at oracle/v1.
# Gas flags identical to run 1: gw 9,100,000 = worst-case v0 suggestion
# 8,254,622 (3-fresh median path) x 1.10; O23 adds one IsFresh call — still
# inside the margin. fee 11,375ugnot = gw x 125/100000 (§12 formula).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
RPC="https://rpc.onyx.testnets.gno.land:443"
LOG="$RUNS/m5_onyx_run3.log"
PIDF="$RUNS/m5_onyx_run3.pid"

echo "== stop leftover local rehearsal stack =="
if [ -f /tmp/gnodev.pid ]; then kill "$(cat /tmp/gnodev.pid)" 2>/dev/null && echo "gnodev stopped" || echo "gnodev already gone"; fi
pkill -f "gnodev local" 2>/dev/null && echo "swept gnodev by name" || true
pkill -f gfeed-feeder-rehearsal 2>/dev/null && echo "swept stale rehearsal feeder" || true

echo "== stop any previous onyx run (run1/run2 pidfiles + name sweep) =="
for p in "$RUNS/m5_onyx_run1.pid" "$RUNS/m5_onyx_run2.pid" "$RUNS/m5_onyx_run3.pid"; do
  [ -f "$p" ] && { kill "$(cat "$p")" 2>/dev/null && echo "stopped $p" || echo "$p already gone"; }
done
pkill -f gfeed-feeder-onyx 2>/dev/null && echo "swept stale onyx feeder" || true
sleep 2

echo "== preflight: binary + v1 registration + balances =="
ls -la "$HOME/gfeed-feeder-onyx" || { echo "FATAL: no binary"; exit 1; }
gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1 | grep -E "quorum:|published median" || { echo "FATAL: v1 render unavailable"; exit 1; }
for k in g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0 g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw "$NS"; do
  printf '%s -> ' "$k"
  gnokey query "bank/balances/$k" -remote "$RPC" 2>&1 | grep -E "data:" || true
done

echo "== launch run 3 (graded) $(date '+%F %T %z') =="
: > "$LOG"
GFEED_PASSWORD=dev-only-testnet nohup "$HOME/gfeed-feeder-onyx" \
  -interval 60s \
  -remote "$RPC" -chainid onyx-1 -pkgpath "$ORACLE" \
  -gas-wanted 9100000 -gas-fee 11375ugnot \
  >> "$LOG" 2>&1 &
echo $! > "$PIDF"
echo "launched pid $(cat "$PIDF"), log $LOG"
sleep 20
echo "== first 20s of log =="
tail -5 "$LOG"
