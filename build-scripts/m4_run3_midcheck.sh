#!/usr/bin/env bash
# Run 3 mid-check (fires ~17:49, 1h35m into the graded window). READ-ONLY on the run;
# conditional fresh-curl control ONLY if a below-quorum cluster exists (§13 rule).
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/run3.log"
ORACLE="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0"

echo "=== NOW ==="
date '+%Y-%m-%d %H:%M:%S %z'
launch=$(date -d '2026-11-26 16:14:05' +%s)
now=$(date +%s)
el=$((now-launch))
echo "elapsed since launch: $((el/3600))h $(((el%3600)/60))m of the required 3h (verdict due 19:29)"

echo; echo "=== PROCESSES ==="
pid=$(cat "$RUNS/feeder_run3.pid" 2>/dev/null)
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
  echo "feeder: ALIVE pid $pid  up $(ps -o etimes= -p $pid)s  rss $(ps -o rss= -p $pid)KB"
  echo "sockets held (want 0): $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"
else echo "feeder: NOT RUNNING"; fi
gpid=$(cat "$RUNS/gnodev_run3.pid" 2>/dev/null)
kill -0 "$gpid" 2>/dev/null && echo "gnodev: ALIVE pid $gpid" || echo "gnodev: NOT RUNNING"

echo; echo "=== TALLY ==="
echo "cycles:        $(grep -c 'cycle ' "$LOG")"
echo "HEALTHY:       $(grep -c '(HEALTHY' "$LOG")"
echo "BELOW-QUORUM:  $(grep -c 'BELOW-QUORUM' "$LOG")"
echo "SUBMIT-ERR:    $(grep -c 'SUBMIT-ERR' "$LOG")"
echo "FETCH-ERR:     $(grep -c 'FETCH-ERR' "$LOG")"
echo "ALERT lines:   $(grep -c 'ALERT:' "$LOG")"
echo "RECOVERED:     $(grep -c 'RECOVERED:' "$LOG")"
bq=$(grep -c 'BELOW-QUORUM' "$LOG")
if [ "$bq" -gt 0 ]; then echo "--- the below-quorum lines ---"; grep 'BELOW-QUORUM' "$LOG" | cut -c1-200; fi
al=$(grep -c 'ALERT:' "$LOG")
if [ "$al" -gt 0 ]; then echo "--- ALERT/RECOVERED lines ---"; grep -E 'ALERT:|RECOVERED:' "$LOG"; fi

echo; echo "=== LONGEST HEALTHY STREAK ==="
grep 'cycle ' "$LOG" | awk '{ if ($0 ~ /\(HEALTHY/) { s++; if (s>best) best=s } else s=0 } END { print best" consecutive (current tail streak: "s")" }'

echo; echo "=== GAPS >4 MIN BETWEEN CYCLES (sleep detection) ==="
grep 'cycle ' "$LOG" | awk '{print $2, $3}' | while read d t; do
  echo "$(date -d "$d $t" +%s 2>/dev/null) $d $t"
done | awk 'NR>1 { gap=$1-prev; if (gap>240) printf "  GAP %ds (%.1f min) between %s and %s %s\n", gap, gap/60, prevts, $2, $3 } { prev=$1; prevts=$2" "$3 }'
echo "(nothing above = continuous, machine never slept)"

echo; echo "=== LAST 2 CYCLES ==="
grep 'cycle ' "$LOG" | tail -2 | cut -c1-190

echo; echo "=== DASHBOARD ==="
gnokey query "vm/qrender" -remote http://127.0.0.1:26657 -data "$ORACLE:" 2>&1 | grep -E "published median|GetPrice status|quorum:|chain height" | head -4

echo; echo "=== CONDITIONAL REGRESSION CHECK (§13: only if any all-source failure cluster) ==="
allsrc=$(grep 'cycle ' "$LOG" | grep -c 'BELOW-QUORUM.*SUBMIT-ERR.*SUBMIT-ERR\|BELOW-QUORUM.*FETCH-ERR.*FETCH-ERR' || true)
# broader: any cycle where all three names carry an ERR
allsrc2=$(grep 'cycle ' "$LOG" | awk '{ n=gsub(/ERR\(/,"&"); if (n>=3) c++ } END { print c+0 }')
if [ "${allsrc2:-0}" -gt 0 ]; then
  echo "ALL-SOURCE FAILURE CYCLES FOUND: $allsrc2 — running fresh-curl control + socket forensics"
  for u in "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT" \
           "https://api.kraken.com/0/public/Ticker?pair=GNOTUSD" \
           "https://api.coingecko.com/api/v3/simple/price?ids=gnoland&vs_currencies=usd"; do
    curl -s -o /dev/null -w "  fresh curl -> HTTP %{http_code} in %{time_total}s: $u\n" --max-time 10 "$u"
  done
  echo "  feeder sockets: $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"
  ss -tanp 2>/dev/null | grep "pid=$pid," | head -5 || echo "  no ESTABLISHED sockets held by feeder"
else
  echo "no all-source failure cycles in the log — regression check not needed"
fi
