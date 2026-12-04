#!/usr/bin/env bash
# M4 exit criterion 3: demo-mode poisoning triggers an on-chain rejection.
# Runs the feeder with -poison kucoin (x2 = ~100% off, 10x the guard
# threshold) against live gnodev, then asserts the dashboard evidence:
#   - kucoin's rejected count INCREASED, with a "(last X% off)" reason
#   - the published median stayed HONEST (guard refused the lie)
#   - feed still ANSWERING with full quorum (poison can't take down the feed)
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"
ORACLE="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0"
BOT="/mnt/c/Users/USER/computing  logic/gfeed/bot"
FAILS=0

assert_has() { # label, haystack, needle (fixed string)
  if printf '%s\n' "$2" | grep -qF "$3"; then echo "PASS: $1 ('$3')"
  else echo "FAIL: $1 - missing '$3'"; FAILS=$((FAILS+1)); fi
}

rej_count() { # source -> rejected count from its render row
  gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>/dev/null \
    | grep "| $1 " | awk -F'|' '{print $7}' | grep -oE '[0-9]+' | head -1
}

echo "=== 1. gates ==="
cd "$BOT" || exit 1
gofmt -l . ; gofmt -w . ; gofmt -l . && echo "(fmt clean)"
go vet ./... && echo "vet clean"
go test ./... 2>&1 | tail -6 || exit 1

echo
echo "=== 2. gnodev readiness + baseline ==="
if ! gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" >/dev/null 2>&1; then
  echo "FATAL: gnodev not answering"; exit 1
fi
BEFORE=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>/dev/null)
PRE_REJ=$(rej_count kucoin); PRE_REJ=${PRE_REJ:-0}
echo "kucoin rejected-count before: $PRE_REJ"
printf '%s\n' "$BEFORE" | grep -E "published median|GetPrice status|quorum:" | head -3

echo
echo "=== 3. POISON RUN: feeder -once -poison kucoin ==="
OUT=$(GFEED_PASSWORD="dev-only-testnet" go run ./cmd/feeder -once -poison kucoin 2>&1)
RC=$?
printf '%s\n' "$OUT"
if [ $RC -ne 0 ]; then echo "FAIL: poison run exited $RC (tx should SUCCEED - rejection is non-panicking by design)"; FAILS=$((FAILS+1)); fi
assert_has "poison banner shown" "$OUT" "POISON MODE ENABLED"
# Extract kucoin's submitted price from the cycle line and check it is
# corrupted numerically (not by string prefix - the market moves).
# Honest band is ~$0.045-$0.055; x2 lands ~90000-110000 micro. Anything
# above 60000 micro is provably not an honest fetch.
KUC=$(printf '%s\n' "$OUT" | grep -oE 'kucoin \$[0-9]+\.[0-9]+' | head -1 | sed 's/kucoin \$//')
KUC_MICRO=$(printf '%s' "$KUC" | tr -d '.' | sed 's/^0*//'); KUC_MICRO=${KUC_MICRO:-0}
echo "kucoin submitted: \$$KUC = $KUC_MICRO micro-USD"
if [ "$KUC_MICRO" -gt 60000 ] && [ "$KUC_MICRO" -lt 150000 ]; then echo "PASS: kucoin submitted a corrupted (~2x) price"
else echo "FAIL: kucoin price $KUC_MICRO micro is not in the corrupted band (60000,150000)"; FAILS=$((FAILS+1)); fi

echo
echo "=== 4. dashboard evidence AFTER ==="
sleep 2
AFTER=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>/dev/null)
printf '%s\n' "$AFTER" | grep -E "published median|GetPrice status|quorum:|kucoin|kraken|coingecko" | head -8
POST_REJ=$(rej_count kucoin); POST_REJ=${POST_REJ:-0}
echo "kucoin rejected-count after: $POST_REJ (before: $PRE_REJ)"
if [ "$POST_REJ" -gt "$PRE_REJ" ]; then echo "PASS: kucoin rejected-count increased"
else echo "FAIL: rejected-count did not increase ($PRE_REJ -> $POST_REJ)"; FAILS=$((FAILS+1)); fi
assert_has "rejection reason recorded" "$(printf '%s\n' "$AFTER" | grep '| kucoin ')" "off)"
assert_has "feed still ANSWERING" "$AFTER" "ANSWERING"
assert_has "median still honest (in the \$0.04 band)" "$(printf '%s\n' "$AFTER" | grep 'published median')" '$0.04'

echo
echo "############ RESULT ############"
if [ "$FAILS" = 0 ]; then echo "DEMO-MODE POISON DRILL: ALL ASSERTIONS PASSED"; else echo "$FAILS ASSERTIONS FAILED"; fi
exit "$FAILS"
