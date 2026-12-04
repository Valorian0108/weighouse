#!/usr/bin/env bash
# M7.3 full regression: every waag package, receipts to gfeed-runs.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1

TOTAL_PASS=0
TOTAL_FAIL=0
for PKG in ./contracts/p/feedmath/v0 ./contracts/p/lendmath/v0 ./contracts/r/oracle/v1 ./contracts/r/demo/v1 ./contracts/r/bank/v1; do
  NAME=$(echo "$PKG" | tr '/' '_')
  LOG="$RUNS/m7_regression_$NAME.log"
  gno test -v "$PKG" > "$LOG" 2>&1
  RC=$?
  PASSED=$(grep -cE '^--- PASS: ' "$LOG")
  FAILED=$(grep -cE '^--- FAIL: ' "$LOG")
  RESULT=$(tail -1 "$LOG")
  echo "$PKG exit=$RC pass=$PASSED fail=$FAILED | $RESULT"
  TOTAL_PASS=$((TOTAL_PASS + PASSED))
  TOTAL_FAIL=$((TOTAL_FAIL + FAILED))
done
echo "TOTAL: pass=$TOTAL_PASS fail=$TOTAL_FAIL"
