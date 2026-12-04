#!/usr/bin/env bash
# M7.3 bank gates: fmt + full gno test suite. Receipts land in gfeed-runs
# per the persistent-evidence rule (master doc S13).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
PKG="./contracts/r/bank/v1"

echo "== gofmt check, explicit .gno files (empty output = clean) =="
gofmt -l "$PKG"/*.gno
echo "gofmt exit: $?"

echo "== gno test =="
gno test -v "$PKG" > "$RUNS/m7_bank_gnotest.log" 2>&1
echo "gno test exit: $?"
echo "result line:   $(tail -1 "$RUNS/m7_bank_gnotest.log")"
echo "top-level passed: $(grep -cE '^--- PASS: ' "$RUNS/m7_bank_gnotest.log")"
echo "FAIL lines:       $(grep -cE 'FAIL' "$RUNS/m7_bank_gnotest.log")"
echo "--- test names ---"
grep -E "^--- (PASS|FAIL): " "$RUNS/m7_bank_gnotest.log" | sed 's/^--- /  /; s/ (.*//'
echo "--- failure detail (first 80 matching lines, empty = clean) ---"
grep -nE "FAIL|\.gno:[0-9]+|panic|expected|got .* want" "$RUNS/m7_bank_gnotest.log" | head -80
