#!/usr/bin/env bash
# RUN 3 final tally at stop, then stop the feeder (verdict passed; gnodev stays up).
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/run3.log"
ORACLE="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0"

echo "=== FINAL TALLY AT STOP ($(date '+%Y-%m-%d %H:%M:%S %z')) ==="
echo "cycles:        $(grep -c 'cycle ' "$LOG")"
echo "HEALTHY:       $(grep -c '(HEALTHY' "$LOG")"
echo "BELOW-QUORUM:  $(grep -c 'BELOW-QUORUM' "$LOG")"
echo "SUBMIT-ERR:    $(grep -c 'SUBMIT-ERR' "$LOG")"
echo "ALERT lines:   $(grep -c 'ALERT:' "$LOG")"
echo "first: $(grep 'cycle ' "$LOG" | head -1 | awk '{print $2, $3}')"
echo "last:  $(grep 'cycle ' "$LOG" | tail -1 | awk '{print $2, $3}')"
f=$(grep 'cycle ' "$LOG" | head -1 | awk '{print $2, $3}')
l=$(grep 'cycle ' "$LOG" | tail -1 | awk '{print $2, $3}')
span=$(( $(date -d "$l" +%s) - $(date -d "$f" +%s) ))
echo "span: $((span/3600))h $(((span%3600)/60))m $((span%60))s"
grep 'cycle ' "$LOG" | awk '{ if ($0 ~ /\(HEALTHY/) { s++; if (s>best) best=s } else s=0 } END { print "longest HEALTHY streak: "best" consecutive" }'
echo "log file: $(ls -la "$LOG" | awk '{print $5" bytes"}'), $(wc -l < "$LOG") lines"

echo; echo "=== STOPPING FEEDER (verdict procedure) ==="
pid=$(cat "$RUNS/feeder_run3.pid" 2>/dev/null)
if kill -0 "$pid" 2>/dev/null; then
  kill "$pid"; sleep 2
  kill -0 "$pid" 2>/dev/null && { echo "still alive, sending TERM again"; kill "$pid"; sleep 2; }
  kill -0 "$pid" 2>/dev/null && echo "WARN: feeder did not stop" || echo "feeder stopped cleanly (pid $pid)"
else
  echo "feeder was not running"
fi

echo; echo "=== FINAL DASHBOARD STATE (gnodev intentionally left running) ==="
gnokey query "vm/qrender" -remote http://127.0.0.1:26657 -data "$ORACLE:" 2>&1 | grep -E "chain height|published median|GetPrice status|quorum:" | head -4
gpid=$(cat "$RUNS/gnodev_run3.pid" 2>/dev/null)
kill -0 "$gpid" 2>/dev/null && echo "gnodev: still ALIVE (pid $gpid) — dashboard viewable at http://localhost:8888/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0" || echo "gnodev: not running"
