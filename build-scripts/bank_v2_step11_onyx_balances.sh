#!/usr/bin/env bash
# Read-only Onyx pre-deploy check for the Railway feeder pilot: confirm the three
# Onyx feeder keys hold testnet GNOT for gas, and report the Onyx oracle's current
# freshness. Onyx gas is free (faucet), so if a feeder is dry the owner just
# faucets it. Nothing here broadcasts or spends.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
strip() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
echo "=== Onyx pre-deploy check: $(date '+%F %T %z') ==="
echo "height: $(curl -s -m 20 "$RPC/status" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["sync_info"]["latest_block_height"])' 2>/dev/null)"
echo "-- Onyx feeder balances (need testnet GNOT for gas):"
for kv in coingecko:g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw kraken:g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh kucoin:g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0; do
  n="${kv%%:*}"; a="${kv##*:}"
  echo "   feeder-$n: $(gnokey query "bank/balances/$a" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1)"
done
echo "-- Onyx oracle freshness (is the local loop still keeping it fresh?):"
gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 | strip | grep -iE "median|status|published|quorum" | head -6
echo ONYX_PREDEPLOY_DONE
