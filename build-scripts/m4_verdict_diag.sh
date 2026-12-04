#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
log=/tmp/gfeed_feeder.log

echo "=== NOW ==="
date '+%Y-%m-%d %H:%M:%S %z'

echo
echo "=== HOW MANY FEEDER PROCESSES? (stray duplicate check) ==="
ps -eo pid,etimes,cmd | grep '[g]feed-feeder'

echo
echo "=== ALL BELOW-QUORUM CYCLES: number + time only (cluster map) ==="
grep 'BELOW-QUORUM' $log | sed -E 's/^feeder: ([0-9-]+ [0-9:]+) cycle ([0-9]+).*/\1  cycle \2/'

echo
echo "=== LAST SUCCESSFUL SUBMISSION (last line containing HEIGHT:) ==="
grep 'HEIGHT:' $log | tail -1

echo
echo "=== IS THE HOST NETWORK BACK? direct curl probe, 6s timeout each ==="
for u in \
  "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT" \
  "https://api.kraken.com/0/public/Ticker?pair=GNOTUSD" \
  "https://api.coingecko.com/api/v3/simple/price?ids=gno-land&vs_currencies=usd" ; do
  printf '%-60s ' "$(echo "$u" | cut -d/ -f3)"
  code=$(curl -s -o /tmp/probe.out -w '%{http_code}' --max-time 6 "$u" 2>/dev/null)
  if [ "$code" = "000" ] || [ -z "$code" ]; then
    echo "UNREACHABLE (timeout/dns)"
  else
    echo "HTTP $code  $(head -c 90 /tmp/probe.out)"
  fi
done

echo
echo "=== generic connectivity control (is it ALL internet or just those APIs?) ==="
printf 'example.com  '; curl -s -o /dev/null -w 'HTTP %{http_code} in %{time_total}s\n' --max-time 6 https://example.com || echo UNREACHABLE
printf 'github.com   '; curl -s -o /dev/null -w 'HTTP %{http_code} in %{time_total}s\n' --max-time 6 https://api.github.com || echo UNREACHABLE

echo
echo "=== CHAIN: is height frozen? two reads 8s apart ==="
h1=$(curl -s http://127.0.0.1:26657/status | grep -o '"latest_block_height":"[0-9]*"' | grep -o '[0-9]*')
sleep 8
h2=$(curl -s http://127.0.0.1:26657/status | grep -o '"latest_block_height":"[0-9]*"' | grep -o '[0-9]*')
echo "height now=$h1  after 8s=$h2  (identical = gnodev produces no empty blocks, so on-chain 'age' is frozen)"

echo
echo "=== newest cycles since the probe ==="
grep 'cycle ' $log | tail -3 | cut -c1-160
