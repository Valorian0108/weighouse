#!/usr/bin/env bash
# M8.6 receipt harness, part 2: verify one Onyx transaction from its base64
# hash (the shape Adena returns and the bank page prints). Read-only.
# Success = /tx resolves AND tx_result.ResponseBase.Error is null.
# Prints height, event types and the bank-relevant event attrs; appends to
# gfeed-runs/m8_6_tx_receipts.log.
# Usage: m8_6_verify_tx.sh <label> <base64hash>
set -uo pipefail
LABEL="${1:?usage: m8_6_verify_tx.sh <label> <base64hash>}"
HASH64="${2:?usage: m8_6_verify_tx.sh <label> <base64hash>}"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
RPC="https://rpc.onyx.testnets.gno.land:443"
OUT="$RUNS/m8_6_tx_receipts.log"
mkdir -p "$RUNS"
HX=$(python3 -c "import base64,sys;print('0x'+base64.b64decode(sys.argv[1]).hex())" "$HASH64")
{
echo "=== tx verify: $LABEL · $(date '+%F %T %z') ==="
curl -s "$RPC/tx?hash=$HX" | python3 -c "
import sys, json
d = json.load(sys.stdin)
r = d.get('result') or {}
tr = r.get('tx_result') or {}
rb = tr.get('ResponseBase') or {}
evs = rb.get('Events') or []
types = sorted({e.get('type') for e in evs if e.get('type')})
print('height:', r.get('height'))
print('error:', rb.get('Error'))
print('events:', ', '.join(types) if types else '(none)')
for e in evs:
    for a in (e.get('attrs') or []):
        if a.get('key') in ('func', 'to', 'from', 'value', 'amount_micro_wusd', 'shares'):
            print('  attr', a.get('key'), '=', a.get('value'))
ok = r.get('height') and rb.get('Error') is None
print('VERDICT:', 'OK!' if ok else 'FAILED')
"
} 2>&1 | tee -a "$OUT"
echo "VERIFY_DONE"
