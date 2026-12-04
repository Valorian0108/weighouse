#!/usr/bin/env bash
# M7.3 step 0: confirm the test environment still resolves cross-realm
# imports the way demo/v1 relies on, before building the bank on top.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1

echo "== demo/v1 (imports oracle realm across packages) =="
gno test ./contracts/r/demo/v1 2>&1 | tail -3

echo "== lendmath =="
gno test ./contracts/p/lendmath/v0 2>&1 | tail -2

echo "== how does resolution work? gno env + tool trace =="
gno test -v ./contracts/r/demo/v1 2>&1 | grep -iE 'resolv|workspace|gnowork|import' | head -5
