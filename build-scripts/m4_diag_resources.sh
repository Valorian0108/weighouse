#!/usr/bin/env bash
pid=$(cat /tmp/gfeed_feeder.pid)
echo "=== feeder pid: $pid ==="
echo "elapsed: $(ps -o etimes= -p $pid)s  rss: $(ps -o rss= -p $pid)KB  threads: $(ps -o nlwp= -p $pid)"

echo
echo "=== OPEN FILE DESCRIPTORS (the prime suspect) ==="
nfd=$(ls /proc/$pid/fd 2>/dev/null | wc -l)
echo "open fds: $nfd"
echo "soft limit: $(grep 'Max open files' /proc/$pid/limits | awk '{print $4}')"
echo "--- fd types (top 10) ---"
ls -l /proc/$pid/fd 2>/dev/null | awk '{print $NF}' | sed -E 's/[0-9]+//g' | sort | uniq -c | sort -rn | head -10

echo
echo "=== CHILD PROCESSES of the feeder (leaked gnokey?) ==="
echo "direct children: $(ps --ppid $pid --no-headers 2>/dev/null | wc -l)"
ps --ppid $pid -o pid,stat,etimes,cmd --no-headers 2>/dev/null | head -10
echo "total defunct/zombie in WSL: $(ps -eo stat --no-headers | grep -c Z)"
echo "total gnokey processes alive: $(ps -eo cmd --no-headers | grep -c '[g]nokey')"

echo
echo "=== SOCKET STATE for this pid ==="
ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:' | sed 's/^/sockets held: /'
echo "--- system sockstat ---"
cat /proc/net/sockstat

echo
echo "=== CLOSE_WAIT / TIME_WAIT to the three APIs (body-not-closed leak signature) ==="
ss -tan 2>/dev/null | awk 'NR==1 || /CLOSE-WAIT|TIME-WAIT|SYN-SENT/' | head -20
echo "CLOSE-WAIT total: $(ss -tan 2>/dev/null | grep -c CLOSE-WAIT)"
echo "SYN-SENT total:   $(ss -tan 2>/dev/null | grep -c SYN-SENT)"

echo
echo "=== MEMORY PRESSURE (whole WSL) ==="
free -m
echo "--- feeder in top-5 by RSS? ---"
ps -eo pid,rss,cmd --sort=-rss --no-headers | head -5

echo
echo "=== can a NEW process on this machine still reach kucoin? (control) ==="
curl -s -o /dev/null -w 'fresh curl: HTTP %{http_code} in %{time_total}s\n' --max-time 8 \
  "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT" || echo "fresh curl: FAILED"

echo
echo "=== what does the feeder's own stderr/stdout say besides cycle lines? ==="
grep -vE '^feeder: [0-9]{4}-' /tmp/gfeed_feeder.log | tail -20
echo "(empty above = no panics, no Go runtime errors ever printed)"
