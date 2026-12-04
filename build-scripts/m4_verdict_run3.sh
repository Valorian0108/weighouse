#!/usr/bin/env bash
# RUN 3 VERDICT — full evidence pass (log is on the PERSISTENT Windows side).
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/run3.log"
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
ORACLE="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0"

echo "=== NOW ==="
date '+%Y-%m-%d %H:%M:%S %z'

echo; echo "=== FEEDER PROCESS + BINARY IDENTITY ==="
pid=$(cat "$RUNS/feeder_run3.pid" 2>/dev/null)
echo "pidfile: ${pid:-none}"
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
  echo "alive: YES  up $(ps -o etimes= -p $pid)s  rss $(ps -o rss= -p $pid)KB"
  echo "cmd: $(ps -o cmd= -p $pid)"
  echo "sockets held (want 0): $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"
else echo "alive: NO"; fi
ls -la "$HOME/gfeed-feeder-run3" 2>/dev/null | awk '{print "binary:", $5, $6, $7, $8, $9}'
cd "$REPO" && { echo "repo HEAD: $(git log --oneline -1)"; echo "dirty: $(git status --porcelain | wc -l)"; }

echo; echo "=== TALLY ==="
echo "cycles:        $(grep -c 'cycle ' "$LOG")"
echo "HEALTHY:       $(grep -c '(HEALTHY' "$LOG")"
echo "BELOW-QUORUM:  $(grep -c 'BELOW-QUORUM' "$LOG")"
echo "SUBMIT-ERR:    $(grep -c 'SUBMIT-ERR' "$LOG")"
echo "FETCH-ERR:     $(grep -c 'FETCH-ERR' "$LOG")"
echo "ALERT lines:   $(grep -c 'ALERT:' "$LOG")"
echo "RECOVERED:     $(grep -c 'RECOVERED:' "$LOG")"
echo "first: $(grep 'cycle ' "$LOG" | head -1 | awk '{print $2, $3}')"
echo "last:  $(grep 'cycle ' "$LOG" | tail -1 | awk '{print $2, $3}')"

echo; echo "=== SPAN + 3h CHECK ==="
f=$(grep 'cycle ' "$LOG" | head -1 | awk '{print $2, $3}')
l=$(grep 'cycle ' "$LOG" | tail -1 | awk '{print $2, $3}')
fs=$(date -d "$f" +%s); ls_=$(date -d "$l" +%s)
span=$((ls_-fs))
echo "first->last cycle span: $((span/3600))h $(((span%3600)/60))m $((span%60))s"
launch=$(date -d '2026-11-26 16:14:05' +%s)
now=$(date +%s); el=$((now-launch))
echo "wall clock since launch: $((el/3600))h $(((el%3600)/60))m"
[ "$span" -ge 10800 ] && echo "PASS: continuous span >= 3h" || echo "CHECK: span < 3h"

echo; echo "=== LONGEST HEALTHY STREAK ==="
grep 'cycle ' "$LOG" | awk '{ if ($0 ~ /\(HEALTHY/) { s++; if (s>best) best=s } else s=0 } END { print best" consecutive (tail streak now: "s")" }'

echo; echo "=== EVERY BELOW-QUORUM CYCLE (full context: is each isolated?) ==="
grep 'cycle ' "$LOG" | awk '
{
  for(i=1;i<=NF;i++) if($i=="cycle") n=$(i+1)+0
  bad = ($0 ~ /BELOW-QUORUM/)
  if (bad && !inrun) { inrun=1; sn=n; st=$2" "$3; c=0 }
  if (bad) { c++; en=n; et=$2" "$3 }
  if (!bad && inrun) { inrun=0; printf "  cluster: cycles %d-%d  %s -> %s  (%d cycles)\n", sn, en, st, et, c }
}
END { if (inrun) printf "  cluster: cycles %d-%d  %s -> %s  (%d cycles) [ONGOING]\n", sn, en, st, et, c }
'
echo "(each 1-cycle 'cluster' = isolated blip; multi-cycle clusters = investigate)"

echo; echo "=== NEW BELOW-QUORUM SINCE MID-CHECK (cycle >103)? ==="
grep 'cycle ' "$LOG" | awk '{ for(i=1;i<=NF;i++) if($i=="cycle") n=$(i+1)+0; if (n>103 && $0 ~ /BELOW-QUORUM/) print }' | cut -c1-260
echo "(empty = none new since mid-check)"

echo; echo "=== GAPS >4 MIN BETWEEN CYCLES (sleep detection) ==="
grep 'cycle ' "$LOG" | awk '{print $2, $3}' | while read d t; do
  echo "$(date -d "$d $t" +%s 2>/dev/null) $d $t"
done | awk 'NR>1 { gap=$1-prev; if (gap>240) printf "  GAP %ds (%.1f min) between %s and %s %s\n", gap, gap/60, prevts, $2, $3 } { prev=$1; prevts=$2" "$3 }'
echo "(nothing above = machine never slept; run fully continuous)"

echo; echo "=== REGRESSION CHECK (§13): any all-three-source failure cycles? ==="
allsrc=$(grep 'cycle ' "$LOG" | awk '{ n=gsub(/ERR\(/,"&"); if (n>=3) c++ } END { print c+0 }')
echo "all-source failure cycles: $allsrc"
if [ "$allsrc" -gt 0 ]; then
  echo "-- fresh curl control (a healthy internet NOW while log shows past blips = transient host events, not a wedge) --"
  for u in "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT" \
           "https://api.kraken.com/0/public/Ticker?pair=GNOTUSD" \
           "https://api.coingecko.com/api/v3/simple/price?ids=gnoland&vs_currencies=usd"; do
    curl -s -o /dev/null -w "  HTTP %{http_code} in %{time_total}s: $u\n" --max-time 10 "$u"
  done
  echo "-- feeder socket forensics (fix signature = 0 held) --"
  [ -n "$pid" ] && { echo "  sockets: $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"; ss -tanp 2>/dev/null | grep "pid=$pid," | head -5 || echo "  no ESTABLISHED held by feeder"; }
fi

echo; echo "=== LAST 3 CYCLES ==="
grep 'cycle ' "$LOG" | tail -3 | cut -c1-190

echo; echo "=== DASHBOARD (must say ANSWERING; check rejected counters) ==="
gnokey query "vm/qrender" -remote http://127.0.0.1:26657 -data "$ORACLE:" 2>&1 | sed -n '2,40p'

echo; echo "=== gnodev still healthy? ==="
gpid=$(cat "$RUNS/gnodev_run3.pid" 2>/dev/null)
kill -0 "$gpid" 2>/dev/null && echo "gnodev ALIVE pid $gpid" || echo "gnodev NOT RUNNING"
