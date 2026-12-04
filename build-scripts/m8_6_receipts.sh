#!/usr/bin/env bash
# M8.6 receipt harness, part 1: a labelled chain snapshot for one address.
# Read-only: oracle status, bank vault row, the address's WUSD balance,
# saver shares + savings, native GNOT balance, chain height. Appended to
# gfeed-runs/m8_6_snapshots.log so before/after pairs bracket every flow.
# Usage: m8_6_receipts.sh <label> <address>
set -uo pipefail
LABEL="${1:?usage: m8_6_receipts.sh <label> <address>}"
ADDR="${2:?usage: m8_6_receipts.sh <label> <address>}"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
BANK="gno.land/r/$NS/waag/bank/v1"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
RPC="https://rpc.onyx.testnets.gno.land:443"
OUT="$RUNS/m8_6_snapshots.log"
mkdir -p "$RUNS"

q() { # path data
  curl -s -X POST -H "Content-Type: application/json" --data "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"abci_query\",\"params\":{\"path\":\"$1\",\"data\":\"$(printf '%s' "$2" | base64 -w0)\",\"height\":\"0\",\"prove\":false}}" "$RPC/" \
    | python3 -c "import sys,base64,json;d=json.load(sys.stdin);rb=d['result']['response']['ResponseBase'];print(base64.b64decode(rb['Data']).decode() if rb.get('Data') else 'ERR '+str(rb.get('Error')))"
}

{
echo "=== snapshot: $LABEL · addr $ADDR · $(date '+%F %T %z') ==="
height=$(curl -s "$RPC/status" | python3 -c "import sys,json;print(json.load(sys.stdin)['result']['sync_info']['latest_block_height'])")
echo "chain height: $height"
q "vm/qrender" "$ORACLE:" | grep -E "^(GetPrice status:|published median:)" | sed 's/^/  oracle /'
q "vm/qrender" "$BANK:" | grep -F "$ADDR" | sed 's/^/  vaultrow /'
q "vm/qeval" "$BANK.BalanceOf(address(\"$ADDR\"))" | tr '\n' ' ' | sed 's/^/  wusd /'
echo
q "vm/qeval" "$BANK.SaverSharesOf(address(\"$ADDR\"))" | tr '\n' ' ' | sed 's/^/  shares /'
echo
q "vm/qeval" "$BANK.SaverBalanceMicro(address(\"$ADDR\"))" | tr '\n' ' ' | sed 's/^/  savings /'
echo
# native GNOT balance: probed shape 2026-12-03 — address goes in the PATH
# ("bank/balances/<addr>"), data payload is ignored; plain "bank/balances"
# with the address as data returns /std.InvalidAddressError.
q "bank/balances/$ADDR" "x" | sed 's/^/  gnot /'
} 2>&1 | tee -a "$OUT"
echo "SNAPSHOT_DONE"
