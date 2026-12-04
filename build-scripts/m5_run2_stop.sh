#!/usr/bin/env bash
# stop run 2 (owner-approved), capture final state
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
PIDF="$RUNS/m5_onyx_run2.pid"
PID="$(tr -d '\r' < "$PIDF")"

echo "== stopping run2 pid $PID =="
date '+%F %T %z'
kill "$PID" 2>/dev/null || echo "(already gone?)"
sleep 4
if ps -p "$PID" >/dev/null 2>&1; then echo "SIGTERM ignored -> SIGKILL"; kill -9 "$PID" 2>/dev/null; sleep 2; fi
ps -p "$PID" >/dev/null 2>&1 && echo "!! STILL ALIVE" || echo "run2 stopped"

echo ""
echo "== run2 final log lines =="
tail -3 "$RUNS/m5_onyx_run2.log"
echo "run2 totals: cycles=$(grep -c 'cycle ' "$RUNS/m5_onyx_run2.log" || true) HEALTHY=$(grep -c 'HEALTHY' "$RUNS/m5_onyx_run2.log" || true) BELOW-QUORUM=$(grep -c 'BELOW-QUORUM' "$RUNS/m5_onyx_run2.log" || true) ALERT=$(grep -c 'ALERT' "$RUNS/m5_onyx_run2.log" || true)"
grep 'shutdown' "$RUNS/m5_onyx_run2.log" || true

echo ""
echo "== final balances =="
for name in kucoin:g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0 kraken:g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh coingecko:g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw alice:g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh demo-bob:g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d; do
  nm="${name%%:*}"; addr="${name##*:}"
  printf '%-10s ' "$nm"
  gnokey query "bank/balances/${addr}" -remote "$RPC" 2>&1 | grep 'data:' || true
done

echo ""
echo "== final oracle render (should still be ANSWERING right after stop) =="
gnokey query "vm/qrender" -remote "$RPC" -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v0:" 2>&1 | head -12
