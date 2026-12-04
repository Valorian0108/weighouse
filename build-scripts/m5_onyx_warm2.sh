#!/usr/bin/env bash
# Probe kucoin/kraken API reachability, then retry one warm cycle.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v0"
RPC="https://rpc.onyx.testnets.gno.land:443"

echo "== raw curl: kucoin (10s timeout) =="
curl -sS -m 10 "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT" 2>&1 | head -c 300; echo
echo "== raw curl: kraken (10s timeout) =="
curl -sS -m 10 "https://api.kraken.com/0/public/Ticker?pair=GNOTUSD" 2>&1 | head -c 300; echo
echo "== raw curl: coingecko (10s timeout) =="
curl -sS -m 10 "https://api.coingecko.com/api/v3/simple/price?ids=gnot-land&vs_currencies=usd" 2>&1 | head -c 300; echo

echo "== warm cycle retry =="
GFEED_PASSWORD=dev-only-testnet "$HOME/gfeed-feeder-onyx" -once \
  -remote "$RPC" -chainid onyx-1 -pkgpath "$ORACLE" \
  -gas-wanted 7856029 -gas-fee 9820ugnot 2>&1

echo "== render =="
gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 | sed -n '8,20p'
