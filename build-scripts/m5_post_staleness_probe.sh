#!/usr/bin/env bash
# post-staleness health probe (read-only + ONE kucoin diagnostic request;
# run 2 is an operational run, not graded — exchange probing is allowed)
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"

echo "===== run2 log (last 6) ====="
tail -6 "/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_run2.log"
echo "run2 pid: $(cat "/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_run2.pid")"
ps -o pid,etime,cmd -p "$(tr -d '\r' < "/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_run2.pid")" 2>/dev/null | tail -1

echo ""
echo "===== balances ====="
for name in kucoin:g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0 kraken:g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh coingecko:g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw alice:g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh demo-bob:g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d; do
  nm="${name%%:*}"; addr="${name##*:}"
  printf '%-10s ' "$nm"
  gnokey query "bank/balances/${addr}" -remote "$RPC" 2>&1 | grep 'data:' || true
done

echo ""
echo "===== kucoin diagnostic (DNS + one HTTP probe, 10s timeout) ====="
echo "-- getent hosts api.kucoin.com --"
getent hosts api.kucoin.com || echo "DNS RESOLUTION FAILED"
echo "-- getent hosts api.kraken.com (control) --"
getent hosts api.kraken.com || echo "DNS RESOLUTION FAILED"
echo "-- curl kucoin orderbook level1 --"
curl -sS -m 10 "https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=GNOT-USDT" 2>&1 | head -3
echo ""
echo "-- curl kraken ticker (control) --"
curl -sS -m 10 "https://api.kraken.com/0/public/Ticker?pair=GNOTUSD" 2>&1 | head -c 300
echo ""
