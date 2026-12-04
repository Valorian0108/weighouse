#!/usr/bin/env bash
# Retry verification + pull both txs by hash (DeliverTx result, gas used, fee).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
R="gno.land/r/$NS/waag/oracle/v0"

echo "== tx 1: feedmath addpkg =="
gnokey query txs -remote "$RPC" -data "tm.tx=HMtDFOgsuzrdSVYRnD2rqt5HDClU9QbraXyy55Z2HjY=" 2>&1 | grep -E "height|gasused|gaswanted|amount|Success|error|log" | head -12

echo "== tx 2: oracle addpkg =="
gnokey query txs -remote "$RPC" -data "tm.tx=6JLasRHfaImHLgl6Z2/Z46WF9Zo9v9pZKiEYRcugte8=" 2>&1 | grep -E "height|gasused|gaswanted|amount|Success|error|log" | head -12

echo "== alice balance =="
for i in 1 2 3; do
  OUT=$(gnokey query bank/balances -remote "$RPC" -data "$NS" 2>&1)
  if ! grep -q "connection reset" <<<"$OUT"; then echo "$OUT" | head -8; break; fi
  echo "(attempt $i reset, retrying...)"; sleep 3
done

echo "== render probe (enabled?) =="
for i in 1 2 3; do
  OUT=$(gnokey query vm/qrender -remote "$RPC" -data "$R:" 2>&1)
  if ! grep -q "connection reset" <<<"$OUT"; then echo "$OUT" | head -8; break; fi
  echo "(attempt $i reset, retrying...)"; sleep 3
done
