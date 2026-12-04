#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
PKGP="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/m1/counter/v0"
START=$(date +%s)
# poll every 60s for up to ~75 minutes
for i in $(seq 1 75); do
  OUT=$(gnokey query "vm/qrender" -remote "$RPC" -data "$PKGP:" 2>&1)
  if grep -q "count:" <<<"$OUT"; then
    NOW=$(date +%s)
    echo "=== ACTIVATED at $(date -u +%H:%M:%SZ), $(( (NOW-START)/60 )) min after poll start ==="
    echo "$OUT"
    exit 0
  fi
  sleep 60
done
echo "TIMEOUT: still inert after 75 min of polling"
exit 1
