#!/usr/bin/env bash
# Read-only proof of the owner's two Adena signatures (2026-12-14): look the
# two transaction hashes up BY HEX on the cometbft /tx endpoint (Adena returned
# hex, not base64, which is why the page's height resolver missed), and read
# the owner's v2 position afterwards.
set -uo pipefail
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
BANK="gno.land/r/$NS/waag/bank/v2"
W="g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n"
MINT_TX="a528a4ec93720daecc5713b0a77b3269eb7935be8d085cbc5eb7c23249d2b076"
DEP_TX="95110bc9a60aaac0eee41d1f7c73c3b130f850cec3bb2ba2a84b498e35a84c788"
strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
for h in "$MINT_TX" "$DEP_TX"; do
  echo "--- tx $h"
  curl.exe -s -m 20 "$RPC/tx?hash=0x$h" | head -c 400 | tr -d '\n' | sed 's/","/","\n/g' | head -6
  echo
done
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
echo "--- owner v2 state"
echo "wusd: $(gnokey query vm/qeval -remote "$RPC" -data "$BANK.BalanceOf(\"$W\")" 2>&1 | strip_query | head -1)"
echo "shares: $(gnokey query vm/qeval -remote "$RPC" -data "$BANK.SaverSharesOf(\"$W\")" 2>&1 | strip_query | head -1)"
gnokey query vm/qrender -remote "$RPC" -data "$BANK:" 2>&1 | grep -A3 "## Positions" | head -5
echo OWNER_SIG_PROOF_DONE
