#!/usr/bin/env bash
# M7.2 lendmath gates: fmt + gno test + independent Python cross-check.
# Receipts land in gfeed-runs per the persistent-evidence rule (master doc §13).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
PKG="/mnt/c/Users/USER/computing  logic/gfeed/contracts/p/lendmath/v0"

echo "== gofmt check (empty output = clean) =="
cd "$PKG" || exit 1
gofmt -l . 2>&1
echo "gofmt exit: $?"

echo "== gno test =="
gno test -v . > "$RUNS/m7_lendmath_gnotest.log" 2>&1
echo "gno test exit: $?"
echo "result line:   $(tail -1 "$RUNS/m7_lendmath_gnotest.log")"
echo "top-level:     $(grep -cE '^--- PASS: ' "$RUNS/m7_lendmath_gnotest.log") passed"
echo "any failures:  $(grep -cE 'FAIL' "$RUNS/m7_lendmath_gnotest.log")"
echo "--- top-level test names ---"
grep -E "^--- PASS: " "$RUNS/m7_lendmath_gnotest.log" | sed 's/^--- PASS: /  /; s/ (.*//'

echo "== python cross-check =="
python3 "/mnt/c/Users/USER/computing  logic/m7_lendmath_crosscheck.py" 2>&1 | tee "$RUNS/m7_lendmath_crosscheck.log"
