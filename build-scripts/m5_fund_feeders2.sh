#!/usr/bin/env bash
# M5 feeder funding, attempt set 2: kraken + coingecko only (kucoin already holds 100 GNOT — source TBC with owner).
# Gas facts measured 2026-11-27 11:44Z+01: Onyx block gas price = 1ugnot/1000gas (0.001 ugnot/gas);
# a bank send uses ~0.93-1.24M gas. Use gw 2,000,000 and fee 2500ugnot (price 0.00125, 25% over min).
# Success rule per §13: "OK!" in output. Evidence appended to gfeed-runs/m5_fund_feeders.log
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_fund_feeders.log"
AMT="20000000ugnot"
KR="g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh"
CG="g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw"

{
echo "=== m5_fund_feeders set2: $(date '+%F %T %z') ==="
send_one() {
  local name="$1" dest="$2"
  echo "--- send 20 GNOT to $name ($dest) [gw 2000000 fee 2500ugnot] ---"
  local out
  out="$(printf '%s\n' "$PW" | gnokey maketx send alice \
      -to "$dest" -send "$AMT" \
      -gas-fee 2500ugnot -gas-wanted 2000000 \
      -chainid "$CHAINID" -remote "$RPC" \
      -insecure-password-stdin 2>&1)"
  echo "$out" | grep -E "OK!|HEIGHT|HASH|Error|insufficient|out of gas" | sed 's/^/    tx: /' || true
  if grep -q "OK!" <<<"$out"; then echo "  RESULT: ACCEPTED"; else echo "  RESULT: FAILED — no funds moved"; fi
}
send_one "feeder-kraken"    "$KR"
send_one "feeder-coingecko" "$CG"
echo "=== post-balances (receipt) ==="
for k in alice feeder-kucoin feeder-kraken feeder-coingecko; do
  addr=$(gnokey list 2>/dev/null | grep -w "$k" | grep -o 'g1[0-9a-z]*' | head -1)
  bal=$(gnokey query "bank/balances/$addr" -remote "$RPC" 2>&1 | head -2 | tr '\n' ' ')
  echo "$k ($addr): $bal"
done
echo "=== done $(date '+%F %T %z') ==="
echo FUND2_DONE
} 2>&1 | tee -a "$LOG"
