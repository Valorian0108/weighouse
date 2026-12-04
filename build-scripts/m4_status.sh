#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
log=/tmp/gfeed_feeder.log

echo "=== NOW ==="
date '+%Y-%m-%d %H:%M:%S %z'

echo
echo "=== FEEDER ALIVE? ==="
if [ -f /tmp/gfeed_feeder.pid ]; then
  pid=$(cat /tmp/gfeed_feeder.pid)
  echo "pidfile: $pid"
  if kill -0 "$pid" 2>/dev/null; then echo "alive: YES"; else echo "alive: NO"; fi
else
  echo "no pidfile"
fi

echo
echo "=== CYCLE TALLY ==="
echo "total cycles:       $(grep -c 'cycle ' $log)"
echo "HEALTHY:            $(grep -c '(HEALTHY' $log)"
echo "BELOW-QUORUM:       $(grep -c 'BELOW-QUORUM' $log)"
echo "fetch/submit errors:$(grep -cE 'FETCH-ERR|SUBMIT-ERR' $log)"

echo
echo "=== FIRST / LAST CYCLE ==="
grep 'cycle ' $log | head -1
grep 'cycle ' $log | tail -1

echo
echo "=== ANY ERROR AFTER CYCLE 41 (the outage window)? ==="
grep -E 'FETCH-ERR|SUBMIT-ERR' $log | awk '{ for(i=1;i<=NF;i++) if($i=="cycle") { n=$(i+1)+0; if (n>41) print } }' | head -20
echo "(nothing above = clean since the outage)"

echo
echo "=== LAST 5 CYCLES ==="
grep 'cycle ' $log | tail -5

echo
echo "=== DASHBOARD (render) ==="
gnokey query "vm/qrender" -remote http://127.0.0.1:26657 -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0:" 2>&1 | head -22
