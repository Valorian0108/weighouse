#!/usr/bin/env bash
# RUN 3 verdict: graceful stop + log statistics (run-1 grading pattern).
set -u
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/m5_onyx_run3.log"
PIDF="$RUNS/m5_onyx_run3.pid"
PID=$(cat "$PIDF" 2>/dev/null || echo "")

echo "== stop $(date '+%F %T %z') =="
if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null; then
  kill -TERM "$PID" && echo "SIGTERM sent to $PID"
  for i in $(seq 1 15); do
    kill -0 "$PID" 2>/dev/null || { echo "process exited after ${i}s"; break; }
    sleep 1
  done
  kill -0 "$PID" 2>/dev/null && echo "WARNING: still alive after 15s" || true
else
  echo "pid $PID not running (already stopped?)"
fi
sleep 3
echo "== shutdown lines =="
tail -6 "$LOG"
echo "== leftover feeder processes (must be none) =="
pgrep -af gfeed-feeder || echo "none"
echo "== sockets held by feeder (must be none) =="
pgrep -f gfeed-feeder-onyx > /dev/null && echo "STILL RUNNING" || echo "process gone"

echo ""
echo "############ LOG STATS ############"
CY=$(grep -c 'cycle ' "$LOG")
HE=$(grep -c 'HEALTHY' "$LOG")
BQ=$(grep -c 'BELOW-QUORUM' "$LOG")
AL=$(grep -c 'ALERT' "$LOG")
SE=$(grep -o 'SUBMIT-ERR' "$LOG" | wc -l)
FE=$(grep -o 'FETCH-ERR' "$LOG" | wc -l)
echo "cycles=$CY HEALTHY=$HE BELOW-QUORUM=$BQ ALERT=$AL SUBMIT-ERR=$SE FETCH-ERR=$FE"

echo "== first / last cycle lines =="
grep 'cycle ' "$LOG" | head -1
grep 'cycle ' "$LOG" | tail -1

echo "== timestamp monotonicity + max inter-cycle gap =="
grep -oE '^feeder: [0-9]{4}/[0-9]{2}/[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}' "$LOG" \
  | awk '{print $2, $3}' \
  | python3 -c "
import sys, datetime
ts=[]
for line in sys.stdin:
    d,t=line.split()
    ts.append(datetime.datetime.strptime(d+' '+t,'%Y/%m/%d %H:%M:%S'))
mono=all(ts[i]<=ts[i+1] for i in range(len(ts)-1))
gaps=[(ts[i+1]-ts[i]).total_seconds() for i in range(len(ts)-1)]
print('lines:',len(ts),'monotonic:',mono)
print('span:',ts[0],'->',ts[-1],'=',ts[-1]-ts[0])
if gaps:
    mg=max(gaps); mi=gaps.index(mg)
    print('max gap: %.0fs between %s and %s'%(mg,ts[mi],ts[mi+1]))
    over=[(g,ts[i],ts[i+1]) for i,g in enumerate(gaps) if g>240]
    print('gaps >240s:',len(over))
    for g,a,b in over: print('  %.0fs %s -> %s'%(g,a,b))
"

echo "== every non-HEALTHY cycle (full lines) =="
grep 'cycle ' "$LOG" | grep -v 'HEALTHY' || echo "none"
echo "RUN3_STOP_STATS_DONE"
