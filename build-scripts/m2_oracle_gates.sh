#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
echo "=== fmt -diff (must be empty) ==="
gno fmt -diff ./contracts/r/oracle/v0 2>&1 | head -30
echo "=== applying fmt ==="
gno fmt -w ./contracts/r/oracle/v0 2>&1 | head -3
echo "=== fmt -diff again (must be empty) ==="
gno fmt -diff ./contracts/r/oracle/v0 2>&1 | head -10
echo "=== lint ==="
gno lint ./contracts/r/oracle/v0 2>&1 | head -20
echo "=== test summary ==="
gno test ./contracts/r/oracle/v0 2>&1 | tail -2
gno test ./contracts/p/feedmath/v0 2>&1 | tail -1
