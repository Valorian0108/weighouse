#!/usr/bin/env bash
export PATH="$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
echo "== full oracle render (crash evidence: rejected counters) =="
gnokey query "vm/qrender" -remote "$RPC" -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v0:" 2>&1
echo ""
echo "== kraken live price right now (independent market check) =="
curl -4 -sS -m 8 "https://api.kraken.com/0/public/Ticker?pair=GNOTUSD" 2>&1 | head -c 300
echo ""
echo "== coingecko live price right now =="
curl -4 -sS -m 8 "https://api.coingecko.com/api/v3/simple/price?ids=gnoland&vs_currencies=usd" 2>&1 | head -c 200
echo ""
