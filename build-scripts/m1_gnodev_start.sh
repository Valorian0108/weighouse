#!/usr/bin/env bash
# M1: start gnodev (local chain + gnoweb) detached; log to /tmp/gnodev.log
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
# kill any previous instance
if [ -f /tmp/gnodev.pid ]; then kill "$(cat /tmp/gnodev.pid)" 2>/dev/null; fi
pkill -f "gnodev local" 2>/dev/null
sleep 1
cd "$HOME" || exit 1
nohup gnodev local -no-watch > /tmp/gnodev.log 2>&1 &
echo $! > /tmp/gnodev.pid
echo "gnodev started, pid $(cat /tmp/gnodev.pid)"
# wait for RPC to come up (max ~40s)
for i in $(seq 1 20); do
  sleep 2
  if curl -s --max-time 2 http://127.0.0.1:26657/health > /dev/null 2>&1; then
    echo "RPC_UP after $((i*2))s"
    break
  fi
done
echo "=== last 25 log lines ==="
tail -25 /tmp/gnodev.log
echo "=== health ==="
curl -s http://127.0.0.1:26657/health
echo
echo "=== alice balance on local chain ==="
gnokey query bank/balances/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh -remote http://127.0.0.1:26657
echo "M1_GNODEV_START_DONE"
