#!/usr/bin/env bash
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
cd "/mnt/c/Users/USER/computing  logic/gfeed/bot" || exit 1
export GFEED_PASSWORD='dev-only-testnet'

echo "=== 1. rebuild the feeder binary from the FIXED source ==="
go build -o /tmp/gfeed-feeder ./cmd/feeder && echo "built /tmp/gfeed-feeder" || { echo "BUILD FAILED"; exit 1; }
ls -la /tmp/gfeed-feeder | awk '{print $5, $9}'

echo
echo "=== 2. live fetch proof with the new no-pool client (cmd/quote) ==="
go run ./cmd/quote 2>&1 | tail -12

echo
echo "=== 3. dry run first (discipline: -simulate only before a real tx) ==="
/tmp/gfeed-feeder -once -simulate only 2>&1 | tail -3

echo
echo "=== 4. one REAL cycle with the fixed binary ==="
/tmp/gfeed-feeder -once 2>&1 | tail -3
rc=$?
echo "exit code: $rc (0 = quorum healthy)"

echo
echo "=== 5. relaunch detached, fresh log, new pidfile ==="
nohup /tmp/gfeed-feeder > /tmp/gfeed_feeder.log 2>&1 &
echo $! > /tmp/gfeed_feeder.pid
sleep 2
pid=$(cat /tmp/gfeed_feeder.pid)
echo "new pid: $pid  alive: $(kill -0 $pid 2>/dev/null && echo YES || echo NO)"

echo
echo "=== 6. wait for cycle 1 and confirm it is HEALTHY ==="
for i in $(seq 1 30); do
  if grep -q 'cycle 1 ' /tmp/gfeed_feeder.log 2>/dev/null; then break; fi
  sleep 3
done
grep 'start:' /tmp/gfeed_feeder.log | tail -1
grep 'cycle 1 ' /tmp/gfeed_feeder.log | tail -1 | cut -c1-200

echo
echo "=== 7. how many sockets does the NEW feeder hold between cycles? ==="
sleep 3
echo "sockets held: $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"
echo "(expect ~0 idle https sockets now: keep-alives are disabled, so nothing is pooled between cycles)"
ss -tanp 2>/dev/null | grep "pid=$pid," || echo "no ESTABLISHED connections held by the feeder (correct)"

echo
echo "=== 8. dashboard after the fix ==="
gnokey query "vm/qrender" -remote http://127.0.0.1:26657 -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0:" 2>&1 | sed -n '2,14p'
