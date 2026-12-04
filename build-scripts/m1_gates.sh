#!/usr/bin/env bash
# M1: local gates for the counter realm (fmt -> lint -> test)
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
PKGDIR="/mnt/c/Users/USER/computing  logic/gfeed/contracts/r/m1/counter/v0"
cd "$PKGDIR" || { echo "FAIL: cannot cd to package dir"; exit 1; }

echo "=== gno fmt -diff (fails if formatting differs) ==="
if gno fmt -diff . 2>&1; then echo "FMT_CLEAN"; else echo "FMT_DIFF_RC=$?"; fi

echo "=== gno fmt -w (apply formatting) ==="
gno fmt -w . && echo "FMT_APPLIED"

echo "=== gno lint ==="
if gno lint . 2>&1; then echo "LINT_OK"; else echo "LINT_RC=$?"; fi

echo "=== gno test -v ==="
gno test . -v 2>&1
echo "TEST_RC=$?"
echo "M1_LOCAL_GATES_DONE"
