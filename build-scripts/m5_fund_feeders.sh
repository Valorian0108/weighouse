#!/usr/bin/env bash
# M5 feeder funding: alice -> 3 feeder keys, 20 GNOT each (owner-approved 2026-11-27, ledger O22).
# Doubles as the Onyx min-gas-price measurement:
#   attempt 1: local-style fee  3000ugnot @ gas-wanted 30000000  (0.0001 ugnot/gas)
#   attempt 2: M1-safe fee    100000ugnot @ gas-wanted  500000  (0.2    ugnot/gas; M1 accepted 0.0333)
# CheckTx rejects cost nothing; a landed tx charges the fee cap IN FULL on Onyx (M1 receipt).
# Success rule per §13: "OK!" in output; exit codes NOT trusted. Evidence -> gfeed-runs/m5_fund_feeders.log
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_fund_feeders.log"
AMT="20000000ugnot"

KU="g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0"
KR="g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh"
CG="g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw"

{
echo "=== m5_fund_feeders: $(date '+%F %T %z') ==="

send_one() {
  local name="$1" dest="$2"
  echo "--- send 20 GNOT to $name ($dest) ---"
  echo "  [attempt 1] fee 3000ugnot gw 30000000"
  local out1
  out1="$(printf '%s\n' "$PW" | gnokey maketx send alice \
      -to "$dest" -send "$AMT" \
      -gas-fee 3000ugnot -gas-wanted 30000000 \
      -chainid "$CHAINID" -remote "$RPC" \
      -insecure-password-stdin 2>&1)"
  echo "$out1" | grep -E "OK!|HEIGHT|HASH|Error|error|insufficient|fee" | sed 's/^/    a1: /' || true
  if grep -q "OK!" <<<"$out1"; then echo "  RESULT: attempt1 ACCEPTED (min price <= 0.0001 ugnot/gas)"; return 0; fi
  echo "  [attempt 2] fee 100000ugnot gw 500000"
  local out2
  out2="$(printf '%s\n' "$PW" | gnokey maketx send alice \
      -to "$dest" -send "$AMT" \
      -gas-fee 100000ugnot -gas-wanted 500000 \
      -chainid "$CHAINID" -remote "$RPC" \
      -insecure-password-stdin 2>&1)"
  echo "$out2" | grep -E "OK!|HEIGHT|HASH|Error|error|insufficient|fee" | sed 's/^/    a2: /' || true
  if grep -q "OK!" <<<"$out2"; then echo "  RESULT: attempt2 ACCEPTED (min price in (0.0001, 0.2] ugnot/gas)"; return 0; fi
  echo "  RESULT: BOTH ATTEMPTS FAILED — see lines above; NO funds moved for $name"
  return 1
}

send_one "feeder-kucoin"   "$KU"
send_one "feeder-kraken"   "$KR"
send_one "feeder-coingecko" "$CG"

echo "=== post-balances (receipt) ==="
for k in alice feeder-kucoin feeder-kraken feeder-coingecko; do
  addr=$(gnokey list 2>/dev/null | grep -w "$k" | grep -o 'g1[0-9a-z]*' | head -1)
  bal=$(gnokey query "bank/balances/$addr" -remote "$RPC" 2>&1 | head -2 | tr '\n' ' ')
  echo "$k ($addr): $bal"
done
echo "=== done $(date '+%F %T %z') ==="
echo FUND_DONE
} 2>&1 | tee "$LOG"
