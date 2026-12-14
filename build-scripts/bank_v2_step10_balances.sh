#!/usr/bin/env bash
# Bank v2 Step 10: READ-ONLY balance census of every key in the WSL keybase on
# Onyx, to see the funding options for demo-bob's mint (needs ~45 GNOT of
# collateral for the 1 WUSD minimum at $0.045/GNOT).
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
gnokey list 2>/dev/null | awk '{name=$2; addr=""; for(i=1;i<=NF;i++) if($i=="addr:") addr=$(i+1); if(addr!="") print name, addr}' | while read -r name addr; do
  bal=$(gnokey query "bank/balances/$addr" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1)
  printf '%-16s %s  %s\n' "$name" "$addr" "$bal"
done
echo BALANCE_CENSUS_DONE
