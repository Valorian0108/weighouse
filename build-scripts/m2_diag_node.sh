#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"

echo "=== 1. gnodev processes ==="
ps aux | grep -E "gnodev" | grep -v grep || echo "(none running)"

echo; echo "=== 2. pid file ==="
cat /tmp/gnodev.pid 2>/dev/null; kill -0 "$(cat /tmp/gnodev.pid 2>/dev/null)" 2>/dev/null && echo "pid alive" || echo "pid dead"

echo; echo "=== 3. who listens on 26657/8888 ==="
ss -ltnp 2>/dev/null | grep -E "26657|8888" || echo "(nothing listening)"

echo; echo "=== 4. gnodev.log tail (last 40) ==="
tail -40 /tmp/gnodev.log 2>/dev/null

echo; echo "=== 5. direct RPC probes ==="
curl -s --max-time 3 "$RPC/status" | head -c 300; echo
curl -s --max-time 3 -o /dev/null -w "qrender HTTP %{http_code}\n" \
  "$RPC/vm/qrender?path=gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0:"
