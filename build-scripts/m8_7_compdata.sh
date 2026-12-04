#!/usr/bin/env bash
# Design-comp data read: current oracle + bank renders from Onyx (read-only).
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
ORACLE="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1"
BANK="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1"
echo "== oracle =="
for i in 1 2 3; do
  out="$(gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1)"
  grep -q "GNOT/USD" <<<"$out" && { echo "$out"; break; }
  sleep 3
done
echo "== bank =="
for i in 1 2 3; do
  out="$(gnokey query vm/qrender -remote "$RPC" -data "$BANK:" 2>&1)"
  grep -q "Pool" <<<"$out" && { echo "$out"; break; }
  sleep 3
done
echo "READS_DONE"
