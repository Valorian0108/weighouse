#!/usr/bin/env bash
log=/tmp/gfeed_feeder.log
echo "=== all cycle lines containing an ERR (timestamp + which sources) ==="
grep -E 'FETCH-ERR|SUBMIT-ERR' $log | sed -E 's/feeder: ([0-9-]+ [0-9:]+) cycle ([0-9]+) \(([A-Z-]+), [0-9.]+s\): /\1 c\2 \3 :: /' | cut -c1-220
echo
echo "=== error tokens per source ==="
for s in kucoin kraken coingecko; do
  echo "$s: $(grep -cE "$s [0-9]+ (FETCH|SUBMIT)-ERR|$s .* (FETCH|SUBMIT)-ERR|$s [0-9]+ FETCH-ERR|$s [0-9]+ SUBMIT-ERR" $log)  (fetch: $(grep -c "$s FETCH-ERR\|$s [0-9]* FETCH-ERR" $log))"
done
echo
echo "=== distinct error messages (first 200 chars of each unique shape) ==="
grep -oE '(FETCH|SUBMIT)-ERR\([^)]*\)' $log | sort | uniq -c | sort -rn | head -10 | cut -c1-220
