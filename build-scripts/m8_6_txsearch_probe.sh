#!/usr/bin/env bash
# M8.6: probe Onyx for a tx-search endpoint + re-read bank render (pool rows)
set -uo pipefail
RPC="https://rpc.onyx.testnets.gno.land:443"
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m8_6_snapshots.log"
echo "== probe /tx_search =="
curl -s "$RPC/tx_search?query=%22transfer.recipient=%27g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n%27%22" | head -c 300
echo; echo "== probe /block_results latest (heights around 1598900-1598960) =="
for h in 1598900 1598920 1598940 1598950; do
  echo "--- height $h"
  curl -s "$RPC/block_results?height=$h" | python3 -c "
import sys, json
d = json.load(sys.stdin)
r = (d.get('result') or {})
txs = r.get('txs_results') or []
for i, t in enumerate(txs):
    if t is None: continue
    evs = t.get('ResponseBase', {}).get('Events') or t.get('events') or []
    kinds = sorted({e.get('type') for e in evs if e.get('type')})
    print(' tx', i, 'code', t.get('code'), 'events', kinds)
" 2>&1 | head -6
done
{ echo; echo "== bank render re-read (pool + vaults) $(date '+%F %T %z') =="; } | tee -a "$LOG"
for i in 1 2 3 4 5; do
  out="$(curl -s -X POST -H 'Content-Type: application/json' --data "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"abci_query\",\"params\":{\"path\":\"vm/qrender\",\"data\":\"$(printf 'gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1:' | base64 -w0)\",\"height\":\"0\",\"prove\":false}}" "$RPC/")"
  data="$(python3 -c "import sys,base64,json;d=json.load(sys.stdin);rb=d['result']['response']['ResponseBase'];print(base64.b64decode(rb['Data']).decode() if rb.get('Data') else '')" <<<"$out")"
  if [ -n "$data" ]; then echo "$data" | tee -a "$LOG"; exit 0; fi
  sleep 4
done
echo "bank render unreadable after 5 tries" | tee -a "$LOG"
