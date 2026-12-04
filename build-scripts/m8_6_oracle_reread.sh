#!/usr/bin/env bash
# M8.6: retry-loop re-read of the oracle render for the unfreeze receipt
# (first attempt hit a transient Onyx connection reset).
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m8_6_unfreeze.log"
for i in 1 2 3 4 5; do
  out="$(gnokey query vm/qrender -remote "$RPC" \
    -data 'gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1:' 2>&1)"
  if ! grep -q 'Error' <<<"$out"; then
    { echo; echo "== oracle render re-read (attempt $i) =="; echo "$out" | head -14; } | tee -a "$LOG"
    exit 0
  fi
  sleep 5
done
echo "oracle render still erroring after 5 tries" | tee -a "$LOG"
exit 1
