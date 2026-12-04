#!/usr/bin/env bash
# kucoin IPv6 diagnosis (DNS-level + ONE curl -4 probe; run 2 is operational, not graded)
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
echo "===== 1. A-only vs AAAA via WSL getent ====="
echo "-- ahostsv4 (A records only) --"
getent ahostsv4 api.kucoin.com || echo "NO IPv4 RECORDS RETURNED"
echo "-- ahostsv6 --"
getent ahostsv6 api.kucoin.com | head -3 || echo "no v6"
echo ""
echo "===== 2. host's own IPv6 connectivity ====="
ip -6 addr show scope global 2>/dev/null | grep inet6 || echo "NO GLOBAL IPv6 ADDRESS on this host"
ip -6 route show default 2>/dev/null || echo "NO IPv6 DEFAULT ROUTE"
echo ""
echo "===== 3. curl forcing IPv4 (-4), 10s timeout, one request ====="
curl -4 -sS -m 10 "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT" 2>&1 | head -c 300
echo ""
