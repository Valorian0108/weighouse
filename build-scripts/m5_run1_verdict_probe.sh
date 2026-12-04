#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
REALM="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v0"
PIDF="/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_run1.pid"

echo "===== 1. feeder process alive? ====="
PID=$(tr -d '\r' < "$PIDF")
echo "pidfile says: $PID"
ps -o pid,ppid,etime,rss,cmd -p "$PID" 2>/dev/null || echo "PROCESS NOT FOUND (pid $PID)"
echo "now: $(date '+%F %T %z')"

echo ""
echo "===== 2. realm render (expect ANSWERING + recent median) ====="
gnokey query "vm/qrender" -remote "$RPC" -data "${REALM}:" 2>&1 | head -40

echo ""
echo "===== 3. feeder balances ====="
for name in kucoin:g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0 kraken:g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh coingecko:g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw alice:g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh; do
  nm="${name%%:*}"; addr="${name##*:}"
  echo "--- $nm ($addr) ---"
  gnokey query "bank/balances/${addr}" -remote "$RPC" 2>&1 | head -8
done

echo ""
echo "===== 4. chain height now ====="
gnokey query "vm/qeval" -remote "$RPC" -data "" >/dev/null 2>&1
curl -s "${RPC}/status" 2>/dev/null | tr ',' '\n' | grep -iE "latest_block_height|network" | head -4
