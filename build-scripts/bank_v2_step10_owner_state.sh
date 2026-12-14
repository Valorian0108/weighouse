#!/usr/bin/env bash
# Read-only: what is the owner's Adena account's v2 position right now, and
# what was transaction 674c3112... (the receipt in their screenshot)?
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
BANK="gno.land/r/$NS/waag/bank/v2"
W="g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n"
strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
echo "=== v2 render, owner rows ==="
gnokey query vm/qrender -remote "$RPC" -data "$BANK:" 2>&1 | grep -A2 -B2 "$W" | head -8
echo "=== owner WUSD / shares ==="
echo "wusd: $(gnokey query vm/qeval -remote "$RPC" -data "$BANK.BalanceOf(\"$W\")" 2>&1 | strip_query | head -1)"
echo "shares: $(gnokey query vm/qeval -remote "$RPC" -data "$BANK.SaverSharesOf(\"$W\")" 2>&1 | strip_query | head -1)"
echo "=== tx 674c3112... ==="
gnokey query tx 674c31122cbb5520e881a0bc56fb023cc040c54f3468742ddacbee803619103c -remote "$RPC" 2>&1 | head -20
echo OWNER_STATE_DONE
