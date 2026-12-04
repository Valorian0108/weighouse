#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
echo "=== is gnodev up? ==="
if [ -f /tmp/gnodev.pid ]; then
  PID=$(cat /tmp/gnodev.pid)
  echo "pid file: $PID"
  ps -p "$PID" -o pid,cmd --no-headers 2>/dev/null || echo "(pid $PID not running)"
else
  echo "(no pid file)"
fi
echo "--- RPC reachable? ---"
curl -s --max-time 5 http://127.0.0.1:26657/status 2>&1 | head -c 300 || echo "(rpc unreachable)"
echo
echo "--- gnoweb :8888 reachable? ---"
curl -s --max-time 5 -o /dev/null -w "http %{http_code}\n" http://127.0.0.1:8888/ 2>&1 || echo "(gnoweb unreachable)"
echo "=== keys present in keybase ==="
gnokey list 2>&1 | head -10
