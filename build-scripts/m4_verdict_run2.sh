#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
log=/tmp/gfeed_feeder.log

echo "=== NOW ==="
date '+%Y-%m-%d %H:%M:%S %z'
echo "uptime: $(uptime -p 2>/dev/null)"

echo
echo "=== FEEDER PROCESS ==="
pid=$(cat /tmp/gfeed_feeder.pid 2>/dev/null)
echo "pidfile: ${pid:-none}"
if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
  echo "alive: YES  elapsed: $(ps -o etimes= -p $pid)s  rss: $(ps -o rss= -p $pid)KB"
  echo "cmd: $(ps -o cmd= -p $pid)"
  echo "sockets held (want 0 between cycles): $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"
else
  echo "alive: NO"
fi

echo
echo "=== TALLY ==="
echo "total cycles:      $(grep -c 'cycle ' $log)"
echo "HEALTHY:           $(grep -c '(HEALTHY' $log)"
echo "BELOW-QUORUM:      $(grep -c 'BELOW-QUORUM' $log)"
echo "SUBMIT-ERR:        $(grep -c 'SUBMIT-ERR' $log)"
echo "FETCH-ERR:         $(grep -c 'FETCH-ERR' $log)"
echo "ALERT lines:       $(grep -c 'ALERT:' $log)"
echo "RECOVERED lines:   $(grep -c 'RECOVERED:' $log)"
echo "first: $(grep 'cycle ' $log | head -1 | awk '{print $2, $3}')"
echo "last:  $(grep 'cycle ' $log | tail -1 | awk '{print $2, $3}')"

echo
echo "=== LONGEST HEALTHY STREAK ==="
grep 'cycle ' $log | awk '{ if ($0 ~ /\(HEALTHY/) { s++; if (s>best) best=s } else s=0 } END { print best" consecutive" }'

echo
echo "=== BELOW-QUORUM CLUSTERS ==="
grep 'cycle ' $log | awk '
{
  ts=$2" "$3
  for(i=1;i<=NF;i++) if($i=="cycle") n=$(i+1)+0
  bad = ($0 ~ /BELOW-QUORUM/)
  if (bad && !inrun) { inrun=1; sn=n; st=ts; c=0 }
  if (bad) { c++; en=n; et=ts }
  if (!bad && inrun) { inrun=0; printf "  cycles %d-%d  %s -> %s  (%d cycles)\n", sn, en, st, et, c }
}
END { if (inrun) printf "  cycles %d-%d  %s -> %s  (%d cycles) [ONGOING]\n", sn, en, st, et, c }
'
echo "(nothing listed = zero failed clusters)"

echo
echo "=== EVERY DISTINCT ERROR IN THE LOG ==="
grep -oE '(FETCH|SUBMIT)-ERR\([^)]*\)' $log | sed -E 's/[0-9]+/N/g' | sort | uniq -c | sort -rn | head -10

echo
echo "=== TIME GAPS > 4 MINUTES BETWEEN CYCLES (sleep/suspend detection) ==="
grep 'cycle ' $log | awk '{print $2, $3}' | while read d t; do
  echo "$(date -d "$d $t" +%s 2>/dev/null) $d $t"
done | awk 'NR>1 { gap=$1-prev; if (gap>240) printf "  gap %ds (%.1f min) between %s and %s %s\n", gap, gap/60, prevts, $2, $3 } { prev=$1; prevts=$2" "$3 }'

echo
echo "=== SPAN: first to last cycle ==="
f=$(grep 'cycle ' $log | head -1 | awk '{print $2, $3}')
l=$(grep 'cycle ' $log | tail -1 | awk '{print $2, $3}')
fs=$(date -d "$f" +%s 2>/dev/null); ls_=$(date -d "$l" +%s 2>/dev/null)
if [ -n "$fs" ] && [ -n "$ls_" ]; then
  span=$((ls_-fs)); echo "  $f -> $l = $((span/3600))h $(((span%3600)/60))m"
fi

echo
echo "=== DASHBOARD ==="
gnokey query "vm/qrender" -remote http://127.0.0.1:26657 -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0:" 2>&1 | sed -n '2,20p'

echo
echo "=== LAST 3 CYCLES ==="
grep 'cycle ' $log | tail -3 | cut -c1-190
