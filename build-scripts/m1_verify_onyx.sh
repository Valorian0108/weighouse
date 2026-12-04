#!/usr/bin/env bash
# M1: verify Onyx deploy + measure gpas approval wait (doc §12 / ledger O16)
RPC="https://rpc.onyx.testnets.gno.land:443"
PKGP="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/m1/counter/v0"
START=$(date +%s)
for i in $(seq 1 30); do
  CODE=$(curl -s -o /tmp/render_out.txt -w "%{http_code}" --max-time 10 "$RPC/vm/qrender?data=$PKGP:")
  if [ "$CODE" = "200" ]; then
    NOW=$(date +%s)
    echo "RENDER_LIVE after $((NOW-START))s of polling (attempt $i)"
    echo "--- render output ---"
    cat /tmp/render_out.txt
    echo "--- end ---"
    exit 0
  fi
  echo "attempt $i: HTTP $CODE ($(head -c 60 /tmp/render_out.txt | tr -d '\n'))"
  sleep 4
done
echo "TIMEOUT: realm not visible after ~120s"
exit 1
