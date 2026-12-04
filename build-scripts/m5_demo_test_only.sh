#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1

echo "=== fmt -diff (must be empty) ==="
gno fmt -diff ./contracts/r/demo/v0 2>&1 | head -20
echo "=== lint (must be empty) ==="
gno lint ./contracts/r/demo/v0 2>&1 | head -20
echo "=== test -v (full) ==="
gno test -v ./contracts/r/demo/v0 2>&1 | grep -vE "^\s*$" | tail -80
