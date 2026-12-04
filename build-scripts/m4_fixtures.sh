#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$PATH"
go version
FIX="/mnt/c/Users/USER/computing  logic/gfeed/bot/fetch/fixtures"
mkdir -p "$FIX"
cd "$FIX" || exit 1
curl -s --max-time 15 "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT" -o kucoin_level1.json
curl -s --max-time 15 "https://api.kraken.com/0/public/Ticker?pair=GNOTUSD" -o kraken_ticker.json
curl -s --max-time 15 "https://api.coingecko.com/api/v3/simple/price?ids=gno-land&vs_currencies=usd" -o coingecko_simple.json
ls -la
echo "--- contents ---"
for f in *.json; do echo "== $f"; cat "$f"; echo; done
