#!/usr/bin/env bash
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"

echo "== balance variant A: bank/balances with addr in data =="
gnokey query bank/balances -remote "$RPC" -data "$NS" 2>&1 | head -4
echo "== balance variant B: path includes addr =="
gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | head -4
echo "== balance variant C: auth account =="
gnokey query auth/accounts/$NS -remote "$RPC" 2>&1 | head -20
