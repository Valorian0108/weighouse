#!/usr/bin/env bash
# M7.3: gofmt -w the flagged file, verify clean, re-run the full suite.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
PKG="./contracts/r/bank/v1"

echo "== what gofmt changes =="
gofmt -d "$PKG"/bank.gno | head -40
gofmt -w "$PKG"/*.gno
echo "== gofmt after -w (empty = clean) =="
gofmt -l "$PKG"/*.gno
echo "gofmt exit: $?"

echo "== gno test re-run =="
gno test -v "$PKG" > "$RUNS/m7_bank_gnotest.log" 2>&1
echo "gno test exit: $?"
echo "result line:   $(tail -1 "$RUNS/m7_bank_gnotest.log")"
echo "top-level passed: $(grep -cE '^--- PASS: ' "$RUNS/m7_bank_gnotest.log")"
echo "FAIL lines:       $(grep -cE 'FAIL' "$RUNS/m7_bank_gnotest.log")"
