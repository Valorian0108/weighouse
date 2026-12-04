#!/usr/bin/env bash
# Socket-signature resolution: sample across a cycle boundary so we catch a true
# between-cycles moment, and pull cycle 184-186 lines with exact timestamps.
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/run3.log"
pid=$(cat "$RUNS/feeder_run3.pid" 2>/dev/null)

sample() {
  local n; n=$(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')
  echo "  [$(date '+%H:%M:%S')] sockets=$n"
  ss -tanp 2>/dev/null | grep "pid=$pid," | sed 's/^/    /' | head -4
}

echo "=== cycles 183+ (exact end-times and durations) ==="
grep 'cycle ' "$LOG" | tail -4 | cut -c1-240

echo; echo "=== immediate sample ==="
sample

echo; echo "=== wait for the NEXT cycle line, then sample the between-cycles moment ==="
before=$(grep -c 'cycle ' "$LOG")
got=0
for i in $(seq 1 90); do
  now=$(grep -c 'cycle ' "$LOG")
  if [ "$now" -gt "$before" ]; then
    echo "new cycle logged at $(date '+%H:%M:%S'):"
    grep 'cycle ' "$LOG" | tail -1 | cut -c1-240
    got=1; break
  fi
  sleep 1
done
[ "$got" = 1 ] || echo "(no new cycle within 90s — feeder may have been stopped)"
echo "sample immediately after cycle completion:"
sample
sleep 20
echo "sample +20s later (still between cycles):"
sample

echo; echo "=== kucoin blip timing inside cycle 184 (what the log says) ==="
grep 'cycle 184' "$LOG" | cut -c1-700
