#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
gno test -v ./contracts/r/oracle/v0 > /tmp/orcv2.txt 2>&1
echo "--- scenario tests ---"
grep -E "TestScenario" /tmp/orcv2.txt
echo "PASS: $(grep -c -- '--- PASS' /tmp/orcv2.txt)"
echo "FAIL: $(grep -c -- '--- FAIL' /tmp/orcv2.txt || true)"
tail -2 /tmp/orcv2.txt
