#!/usr/bin/env bash
pid=$(cat /tmp/gfeed_feeder.pid 2>/dev/null)
echo "=== preserving run-1 log as evidence BEFORE anything else ==="
cp /tmp/gfeed_feeder.log /tmp/gfeed_feeder_run1.log
echo "saved: /tmp/gfeed_feeder_run1.log ($(grep -c 'cycle ' /tmp/gfeed_feeder_run1.log) cycles)"

echo
echo "=== stopping the wedged feeder gracefully (SIGTERM) ==="
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
  kill "$pid"
  for i in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
  done
  if kill -0 "$pid" 2>/dev/null; then
    echo "still alive after 10s -> SIGKILL"
    kill -9 "$pid"
    sleep 1
  fi
  kill -0 "$pid" 2>/dev/null && echo "STILL ALIVE (bad)" || echo "stopped cleanly"
else
  echo "not running"
fi

echo
echo "=== last line of the preserved log ==="
tail -1 /tmp/gfeed_feeder_run1.log | cut -c1-140

echo
echo "=== confirm no feeder left running ==="
ps -eo pid,cmd | grep '[g]feed-feeder' || echo "none (clean)"

echo
echo "=== sockets released? ==="
ss -tan state established '( dport = :443 )' 2>/dev/null | head -5
echo "(empty = the 3 blackholed connections are gone with the process)"

echo
echo "=== chain still up and readable? ==="
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
gnokey query "vm/qrender" -remote http://127.0.0.1:26657 -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0:" 2>&1 | sed -n '2,12p'
