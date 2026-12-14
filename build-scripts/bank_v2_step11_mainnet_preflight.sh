#!/usr/bin/env bash
# Step 11 preflight, READ-ONLY against gnoland-1. No keys, no transactions:
# pure RPC queries. Confirms (1) alice can pay, (2) the target package paths
# are unoccupied, (3) the oracle feed state bank v2 will inherit, and (4) the
# feeder key balances that decide how long a mainnet feed can stay fresh.
set -uo pipefail
RPC="https://rpc.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
CDPMATH="gno.land/p/$NS/waag/cdpmath/v0"
BANK="gno.land/r/$NS/waag/bank/v2"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"

echo "=== step 11 mainnet preflight (read-only): $(date '+%F %T %z') ==="
echo "height: $(curl -s -m 20 "$RPC/status" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["sync_info"]["latest_block_height"])')"
echo "alice balance:   $(gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1)"

echo "-- target paths must NOT exist yet"
echo "cdpmath probe: $(gnokey query vm/qeval -remote "$RPC" -data "$CDPMATH.MintingFeeMicroWUSD(1000000)" 2>&1 | strip_query | head -1)"
echo "bank v2 probe: $(gnokey query vm/qeval -remote "$RPC" -data "$BANK.Paused()" 2>&1 | strip_query | head -1)"

echo "-- oracle v1 (already live per O65): feed state bank v2 inherits"
echo "GetPrice(GNOT): $(gnokey query vm/qeval -remote "$RPC" -data "$ORACLE.GetPrice(\"GNOT\")" 2>&1 | strip_query | head -1)"
gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 | strip_query | head -12

echo "-- mainnet feeder key balances (decide feed freshness budget)"
PW="${GNOKEY_PW:-dev-only-testnet}"
for k in feeder-kucoin feeder-kraken feeder-coingecko; do
  addr="$(printf '%s\n' "$PW" | gnokey list 2>/dev/null | awk -v k="$k" '$1==k {print $3}' | head -1)"
  [ -z "$addr" ] && { echo "$k: address not found in keybase"; continue; }
  echo "$k ($addr): $(gnokey query "bank/balances/$addr" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1)"
done
echo STEP11_PREFLIGHT_DONE
