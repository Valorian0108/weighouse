#!/usr/bin/env bash
# M5: launch the sustained Onyx run (3h exit criterion, owner-approved def).
# 1) stop leftover local rehearsal stack (avoid double-hitting live APIs)
# 2) start feeder against Onyx with worst-case-simulated gas flags
#    gw 9,100,000 = chain suggestion 8,254,622 (3-fresh median path) x 1.10
#    fee 11,375ugnot = gw x 125/100000 (§12 formula)
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v0"
RPC="https://rpc.onyx.testnets.gno.land:443"
LOG="$RUNS/m5_onyx_run1.log"
PIDF="$RUNS/m5_onyx_run1.pid"

echo "== stop leftover rehearsal feeder + gnodev =="
if [ -f "$RUNS/rehearsal_feeder.pid" ]; then
  kill "$(cat "$RUNS/rehearsal_feeder.pid")" 2>/dev/null && echo "rehearsal feeder stopped" || echo "rehearsal feeder already gone"
  rm -f "$RUNS/rehearsal_feeder.pid"
fi
if [ -f "$RUNS/gnodev_rehearsal.pid" ]; then
  kill "$(cat "$RUNS/gnodev_rehearsal.pid")" 2>/dev/null && echo "gnodev stopped" || echo "gnodev already gone"
  rm -f "$RUNS/gnodev_rehearsal.pid"
fi
# fallback sweep by name (pids may be stale after WSL restarts)
pkill -f gfeed-feeder-rehearsal 2>/dev/null && echo "swept stale rehearsal feeder" || true

echo "== stop any previous onyx run =="
if [ -f "$PIDF" ]; then
  kill "$(cat "$PIDF")" 2>/dev/null && echo "previous onyx feeder stopped" || echo "previous already gone"
fi
pkill -f gfeed-feeder-onyx 2>/dev/null && echo "swept stale onyx feeder" || true

echo "== preflight: feeder binary + key balances =="
ls -la "$HOME/gfeed-feeder-onyx" || { echo "FATAL: no binary"; exit 1; }
for k in g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0 g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw; do
  printf '%s -> ' "$k"
  gnokey query "bank/balances/$k" -remote "$RPC" 2>&1 | head -2 | tr '\n' ' '; echo
done

echo "== launch sustained Onyx run =="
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
