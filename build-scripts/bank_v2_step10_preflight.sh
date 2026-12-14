#!/usr/bin/env bash
# Bank v2 Step 10 preflight: READ-ONLY probes of the live Onyx chain before any
# deploy or flow. Changes nothing; prints what Step 10 needs to know.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
BANKV2="gno.land/r/$NS/waag/bank/v2"
BANKV1="gno.land/r/$NS/waag/bank/v1"
CDPMATH="gno.land/p/$NS/waag/cdpmath/v0"

echo "=== 1. chain ==="
curl -s -m 20 "$RPC/status" | grep -E '"network"|"latest_block_height"|"catching_up"' | tr -d ' '

echo; echo "=== 2. oracle render (first 14 lines) ==="
gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 | sed -n '2,15p'

echo; echo "=== 3. cdpmath presence (qeval MintingFeeMicroWUSD(1000000), expect 10000) ==="
gnokey query vm/qeval -remote "$RPC" -data "$CDPMATH.MintingFeeMicroWUSD(1000000)" 2>&1 | head -3

echo; echo "=== 4. bank v2 presence (expect an error: not deployed yet) ==="
gnokey query vm/qrender -remote "$RPC" -data "$BANKV2:" 2>&1 | head -3

echo; echo "=== 5. bank v1 render head (the live testnet bank) ==="
gnokey query vm/qrender -remote "$RPC" -data "$BANKV1:" 2>&1 | sed -n '2,8p'

echo; echo "=== 6. deployer and demo balances ==="
BOB=$(gnokey list 2>/dev/null | awk -v k="demo-bob" '$2==k {for(i=1;i<=NF;i++) if($i=="addr:") print $(i+1)}' | head -1)
echo "alice: $NS"
gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | head -3
echo "demo-bob: $BOB"
[ -n "$BOB" ] && gnokey query "bank/balances/$BOB" -remote "$RPC" 2>&1 | head -3
echo PREFLIGHT_DONE
