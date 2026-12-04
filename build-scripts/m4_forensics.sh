#!/usr/bin/env bash
# Forensics: what happened to gnodev around 14:40-14:41?
echo "=== gnodev processes (full lines) ==="
ps aux | grep '[g]nodev' 
echo
echo "=== pid file vs reality ==="
echo "pidfile says: $(cat /tmp/gnodev.pid 2>/dev/null)"
echo
echo "=== gnodev log: last 25 lines ==="
tail -25 /tmp/gnodev.log
echo
echo "=== gnodev log: restart/genesis markers with timestamps ==="
grep -n -i -e 'genesis' -e 'starting' -e 'listening' -e 'ready' -e 'panic' -e 'error' /tmp/gnodev.log | tail -20
echo
echo "=== full current render ==="
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
gnokey query "vm/qrender" -remote http://127.0.0.1:26657 -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0:" 2>&1 | head -20
echo
echo "=== rpc status height ==="
curl -s http://127.0.0.1:26657/status | grep -o '"latest_block_height":"[0-9]*"'
echo
echo "=== gnodev data dir? ==="
ls -la ~/.gnodev 2>/dev/null | head -5 || echo "no ~/.gnodev"
