#!/usr/bin/env bash
# Faucet pre-flight: list feeder key addresses + current Onyx balances (receipts for the walkthrough)
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
echo "date: $(date '+%F %T %z')"
echo "gnokey: $(command -v gnokey || echo NOT_FOUND)"
echo
for k in alice feeder-kucoin feeder-kraken feeder-coingecko; do
  addr=$(gnokey list 2>/dev/null | grep -w "$k" | grep -o 'g1[0-9a-z]*' | head -1)
  if [ -z "$addr" ]; then
    echo "$k: KEY NOT FOUND"
    continue
  fi
  bal=$(gnokey query "bank/balances/$addr" -remote "$RPC" 2>&1 | head -3 | tr '\n' ' ')
  echo "$k = $addr"
  echo "   balance: $bal"
done
echo "PREFLIGHT_DONE"
