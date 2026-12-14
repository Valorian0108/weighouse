#!/usr/bin/env bash
# Read-only: prove the owner's two Adena signatures by hex hash on /tx and
# read the owner's v2 savings afterwards. Written as a file because inline
# quoting through powershell into wsl eats the inner quotes.
set -uo pipefail
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
BANK="gno.land/r/$NS/waag/bank/v2"
W="g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n"
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
for h in a528a4ec93720daecc5713b0a77b3269eb7935be8d085cbc5eb7c23249d2b076 95110bc9a60aaac0eee41d1f7c73c3b130f850cec3bb2ba2a84b498e35a84c788; do
  echo "--- tx $h"
  curl -s -m 25 "$RPC/tx?hash=0x$h" | python3 -c 'import json,sys; j=json.load(sys.stdin); r=j.get("result") or {}; tx=r.get("tx_result") or {}; print("height", r.get("height"), "code", tx.get("code"))'
done
echo "shares: $(gnokey query vm/qeval -remote "$RPC" -data "$BANK.SaverSharesOf(\"$W\")" 2>&1 | awk 'NR==2')"
echo "wusd:   $(gnokey query vm/qeval -remote "$RPC" -data "$BANK.BalanceOf(\"$W\")" 2>&1 | awk 'NR==2')"
echo OWNER_SIG_PROOF2_DONE
