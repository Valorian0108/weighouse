#!/usr/bin/env bash
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_run2.log"
PIDF="/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_run2.pid"
tail -4 "$LOG"
PID="$(tr -d '\r' < "$PIDF")"
if ps -p "$PID" >/dev/null 2>&1; then echo "run2 pid $PID ALIVE"; else echo "run2 pid $PID DEAD"; fi
echo "cycles so far: $(grep -c 'cycle ' "$LOG" || true)"
echo "HEALTHY: $(grep -c 'HEALTHY' "$LOG" || true)  BELOW-QUORUM: $(grep -c 'BELOW-QUORUM' "$LOG" || true)  ALERT: $(grep -c 'ALERT' "$LOG" || true)"
