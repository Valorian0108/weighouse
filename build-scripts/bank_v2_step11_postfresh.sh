#!/usr/bin/env bash
# Read-only: after a mainnet feed freshen, confirm the oracle median is fresh
# (ANSWERING) and re-probe whether gpao has enabled cdpmath/v0 and bank/v2 yet.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
CDPMATH="gno.land/p/$NS/waag/cdpmath/v0"
BANK="gno.land/r/$NS/waag/bank/v2"
strip() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
echo "=== step 11 post-freshen verify: $(date '+%F %T %z') ==="
echo "height: $(curl -s -m 20 "$RPC/status" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["sync_info"]["latest_block_height"])')"
echo "-- oracle GetPrice(GNOT):"
echo "   $(gnokey query vm/qeval -remote "$RPC" -data "$ORACLE.GetPrice(\"GNOT\")" 2>&1 | strip | head -1)"
echo "-- oracle render (status line):"
gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 | strip | grep -iE "median|status|quorum|fresh|published" | head -6
echo "-- bank v2 activation probe:"
echo "   cdpmath: $(gnokey query vm/qeval -remote "$RPC" -data "$CDPMATH.MintingFeeMicroWUSD(1000000)" 2>&1 | strip | head -1)"
echo "   bank/v2: $(gnokey query vm/qeval -remote "$RPC" -data "$BANK.Paused()" 2>&1 | strip | head -1)"
echo "-- feeder balances after one real cycle:"
for kv in coingecko:g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw kraken:g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh kucoin:g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0; do
  n="${kv%%:*}"; a="${kv##*:}"
  echo "   feeder-$n: $(gnokey query "bank/balances/$a" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1)"
done
echo STEP11_POSTFRESH_DONE
