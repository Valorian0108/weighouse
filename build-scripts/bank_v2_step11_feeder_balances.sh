#!/usr/bin/env bash
# Read-only: mainnet balances of the three feeder source keys. Decides whether
# the mainnet feed can be freshened (each SubmitPrice burns gas) and for how long.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.gno.land:443"
for kv in coingecko:g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw kraken:g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh kucoin:g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0; do
  n="${kv%%:*}"; a="${kv##*:}"
  echo "feeder-$n ($a): $(gnokey query "bank/balances/$a" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1)"
done
echo FEEDER_MAINNET_BAL_DONE
