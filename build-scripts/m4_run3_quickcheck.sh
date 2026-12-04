#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/run3.log"
echo "now: $(date '+%Y-%m-%d %H:%M:%S %z')"
pid=$(cat "$RUNS/feeder_run3.pid" 2>/dev/null)
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
  echo "feeder: ALIVE pid $pid, up $(ps -o etimes= -p $pid)s, sockets held: $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"
else
  echo "feeder: NOT RUNNING"
fi
gpid=$(cat "$RUNS/gnodev_run3.pid" 2>/dev/null)
kill -0 "$gpid" 2>/dev/null && echo "gnodev: ALIVE pid $gpid" || echo "gnodev: NOT RUNNING"
echo "cycles: $(grep -c 'cycle ' "$LOG" 2>/dev/null)  HEALTHY: $(grep -c '(HEALTHY' "$LOG" 2>/dev/null)  BELOW-QUORUM: $(grep -c 'BELOW-QUORUM' "$LOG" 2>/dev/null)  ALERTs: $(grep -c 'ALERT:' "$LOG" 2>/dev/null)"
echo "gaps >4min between cycles:"
grep 'cycle ' "$LOG" 2>/dev/null | awk '{print $2, $3}' | while read d t; do echo "$(date -d "$d $t" +%s 2>/dev/null) $d $t"; done | awk 'NR>1 { gap=$1-prev; if (gap>240) printf "  gap %ds between %s and %s %s\n", gap, prevts, $2, $3 } { prev=$1; prevts=$2" "$3 }'
echo "(none listed = continuous so far)"
echo "last cycle: $(grep 'cycle ' "$LOG" 2>/dev/null | tail -1 | cut -c1-160)"
gnokey query "vm/qrender" -remote http://127.0.0.1:26657 -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0:" 2>&1 | grep -E "published median|GetPrice status|quorum:" | head -3
