#!/usr/bin/env bash
# quick kucoin re-probe: DNS + TCP + one HTTP request, plus controls
echo "== kucoin DNS =="
getent ahostsv4 api.kucoin.com | head -3 || echo "DNS FAILED"
echo ""
echo "== kucoin TCP 104.18.33.108:443 =="
timeout 6 bash -c 'exec 3<>/dev/tcp/104.18.33.108/443 && echo CONNECTED' 2>&1 || echo "TCP TIMEOUT"
echo "== kucoin TCP 172.64.154.148:443 =="
timeout 6 bash -c 'exec 3<>/dev/tcp/172.64.154.148/443 && echo CONNECTED' 2>&1 || echo "TCP TIMEOUT"
echo ""
echo "== kucoin HTTPS one request =="
curl -4 -sS -m 8 -o /dev/null -w 'HTTP %{http_code} connect=%{time_connect}s total=%{time_total}s\n' "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT" 2>&1
echo ""
echo "== controls =="
curl -4 -sS -m 8 -o /dev/null -w 'kraken:    HTTP %{http_code} total=%{time_total}s\n' "https://api.kraken.com/0/public/Time" 2>&1
curl -4 -sS -m 8 -o /dev/null -w 'coingecko: HTTP %{http_code} total=%{time_total}s\n' "https://api.coingecko.com/api/v3/ping" 2>&1
