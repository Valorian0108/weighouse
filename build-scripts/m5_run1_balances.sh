#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
echo "===== feeder + admin balances (now) ====="
date '+%F %T %z'
for name in kucoin:g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0 kraken:g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh coingecko:g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw alice:g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh; do
  nm="${name%%:*}"; addr="${name##*:}"
  echo "--- $nm ($addr) ---"
  gnokey query "bank/balances/${addr}" -remote "$RPC" 2>&1 | head -8
done
echo "===== chain height now ====="
curl -s "${RPC}/status" | tr ',' '\n' | grep -iE "latest_block_height" | head -2
