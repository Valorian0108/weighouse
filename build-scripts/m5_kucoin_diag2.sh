#!/usr/bin/env bash
# isolate: is ALL cloudflare unreachable, or only kucoin's edge IPs?
echo "== control 1: cloudflare's own 1.1.1.1 (HTTPS) =="
curl -4 -sS -m 8 -o /dev/null -w 'HTTP %{http_code} connect=%{time_connect}s total=%{time_total}s\n' https://1.1.1.1/ 2>&1
echo ""
echo "== control 2: coingecko (also cloudflare-fronted) =="
curl -4 -sS -m 8 -o /dev/null -w 'HTTP %{http_code} connect=%{time_connect}s total=%{time_total}s\n' "https://api.coingecko.com/api/v3/ping" 2>&1
echo ""
echo "== kucoin IP #1 direct: TCP connect test to 104.18.33.108:443 =="
timeout 8 bash -c 'exec 3<>/dev/tcp/104.18.33.108/443 && echo CONNECTED' 2>&1 || echo "TCP CONNECT FAILED/TIMEOUT"
echo ""
echo "== kucoin IP #2 direct: TCP connect test to 172.64.154.148:443 =="
timeout 8 bash -c 'exec 3<>/dev/tcp/172.64.154.148/443 && echo CONNECTED' 2>&1 || echo "TCP CONNECT FAILED/TIMEOUT"
echo ""
echo "== kraken control (known-good) =="
curl -4 -sS -m 8 -o /dev/null -w 'HTTP %{http_code} connect=%{time_connect}s total=%{time_total}s\n' "https://api.kraken.com/0/public/Time" 2>&1
