#!/usr/bin/env bash
log=/tmp/gfeed_feeder_run1.log

echo "=== RUN 1 FINAL TALLY ==="
echo "total cycles:      $(grep -c 'cycle ' $log)"
echo "HEALTHY:           $(grep -c '(HEALTHY' $log)"
echo "BELOW-QUORUM:      $(grep -c 'BELOW-QUORUM' $log)"
echo "SUBMIT-ERR (real): $(grep -c 'SUBMIT-ERR' $log)"
echo "first: $(grep 'cycle ' $log | head -1 | awk '{print $2, $3}')"
echo "last:  $(grep 'cycle ' $log | tail -1 | awk '{print $2, $3}')"

echo
echo "=== OUTAGE CLUSTERS (contiguous runs of BELOW-QUORUM) ==="
grep 'cycle ' $log | awk '
{
  ts=$2" "$3
  for(i=1;i<=NF;i++) if($i=="cycle") n=$(i+1)+0
  bad = ($0 ~ /BELOW-QUORUM/)
  if (bad && !inrun) { inrun=1; startn=n; startts=ts; cnt=0 }
  if (bad) { cnt++; endn=n; endts=ts }
  if (!bad && inrun) { inrun=0; printf "cluster: cycles %d-%d  %s -> %s  (%d cycles)\n", startn, endn, startts, endts, cnt }
}
END { if (inrun) printf "cluster: cycles %d-%d  %s -> %s  (%d cycles) [ONGOING at stop]\n", startn, endn, startts, endts, cnt }
'

echo
echo "=== RECOVERY DETAIL: cycles 172-178 (did it self-heal?) ==="
grep 'cycle ' $log | tail -7 | sed -E 's/(HEIGHT:[ ]*[0-9]+).*/\1/; s/FETCH-ERR\(kucoin[^)]*\).*/FETCH-ERR(all 3 timeouts)/' | cut -c1-170

echo
echo "=== TCP RETRANSMIT LIMIT (explains a ~15min wedge) ==="
echo "tcp_retries2 = $(cat /proc/sys/net/ipv4/tcp_retries2)  (15 => ~925s / ~15.4 min before the kernel kills a silent connection)"
echo "tcp_keepalive_time = $(cat /proc/sys/net/ipv4/tcp_keepalive_time)"

echo
echo "=== longest healthy streak in run 1 ==="
grep 'cycle ' $log | awk '{ if ($0 ~ /\(HEALTHY/) { s++; if (s>best) best=s } else s=0 } END { print best" consecutive healthy cycles" }'

echo
echo "=== rejected-counters changed during run 1? (guard trips) ==="
grep -c 'rejected' $log || true
echo "(the render before stop still showed kucoin 2 / coingecko 1 / kraken 0 = the historic poison-drill numbers, i.e. ZERO new guard rejections in 178 cycles)"
