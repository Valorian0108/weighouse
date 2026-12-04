#!/usr/bin/env bash
log=/tmp/gfeed_feeder.log
echo "cycles so far:        $(grep -c 'cycle ' $log)"
echo "healthy:              $(grep -c '(HEALTHY' $log)"
echo "below-quorum cycles:  $(grep -c 'BELOW-QUORUM' $log)"
echo "fetch/submit errors:  $(grep -cE 'FETCH-ERR|SUBMIT-ERR' $log)"
echo "--- first cycle line ---"
grep 'cycle ' $log | head -1
echo "--- latest cycle line ---"
grep 'cycle ' $log | tail -1
