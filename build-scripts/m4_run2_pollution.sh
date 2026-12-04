#!/usr/bin/env bash
log=/tmp/gfeed_feeder.log
echo "=== run 2 cycles 11 onward, FULL coingecko status ==="
grep 'cycle ' $log | tail -8 | sed -E 's/kucoin [^|]*\| kraken [^|]*\| //' | cut -c1-260

echo
echo "=== every non-healthy source line in run 2 so far ==="
grep -oE '(kucoin|kraken|coingecko) (FETCH-ERR|SUBMIT-ERR)\([^)]*\)' $log | sort | uniq -c

echo
echo "=== is coingecko 429 right now? (single polite request, no retry) ==="
curl -s -o /tmp/cg.out -w 'HTTP %{http_code} in %{time_total}s\n' --max-time 10 \
  "https://api.coingecko.com/api/v3/simple/price?ids=gno-land&vs_currencies=usd"
cat /tmp/cg.out; echo

echo
echo "=== current run 2 tally ==="
echo "cycles: $(grep -c 'cycle ' $log)  healthy: $(grep -c '(HEALTHY' $log)  below-quorum: $(grep -c 'BELOW-QUORUM' $log)"
grep 'cycle ' $log | tail -1 | awk '{print "latest: " $2, $3}'
