#!/usr/bin/env bash
# Onyx RPC health probe: 5 tries, 10s apart. Read-only.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
for i in 1 2 3 4 5; do
  echo "-- probe $i: $(date '+%T %z')"
  out=$(gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | head -2)
  echo "$out"
  if grep -q "ugnot" <<<"$out"; then echo RPC_HEALTHY; exit 0; fi
  sleep 10
done
echo RPC_STILL_DOWN
