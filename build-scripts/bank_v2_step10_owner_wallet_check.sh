#!/usr/bin/env bash
# Step 10 walkthrough support: read-only look at the owner's connected Adena
# account on Onyx (the M8.6 test wallet) before funding it for the signature
# pass: GNOT balance, WUSD balance (bank v2 GRC20 view), and any v1 position.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
W="g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n"
BANKV2="gno.land/r/$NS/waag/bank/v2"
BANKV1="gno.land/r/$NS/waag/bank/v1"
strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
echo "GNOT: $(gnokey query "bank/balances/$W" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1)"
echo "v2 WUSD: $(gnokey query vm/qeval -remote "$RPC" -data "$BANKV2.BalanceOf(\"$W\")" 2>&1 | strip_query | head -1)"
echo "v2 shares: $(gnokey query vm/qeval -remote "$RPC" -data "$BANKV2.SaverSharesOf(\"$W\")" 2>&1 | strip_query | head -1)"
echo "--- v1 render, lines mentioning the wallet ---"
gnokey query vm/qrender -remote "$RPC" -data "$BANKV1:" 2>&1 | grep -n "$W" | head -4
echo WALLET_CHECK_DONE
