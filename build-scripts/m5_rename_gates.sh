#!/usr/bin/env bash
# NAME GATE rename gates: fmt/lint/test after the waag pkgpath rename
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="${GNOROOT:-$HOME/gno-src}"
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
cd "$REPO" || exit 2
echo "=== gno fmt -diff (silent = clean) ==="
gno fmt -diff ./contracts/p/feedmath/v0 ./contracts/r/oracle/v0 2>&1 | head -20
echo "fmt-exit:$?"
echo "=== gno lint (silent = clean) ==="
gno lint ./contracts/p/feedmath/v0 ./contracts/r/oracle/v0 2>&1 | head -20
echo "lint-exit:$?"
echo "=== gno test ==="
gno test ./contracts/p/feedmath/v0 ./contracts/r/oracle/v0 2>&1 | tail -25
echo "=== bot gates ==="
cd "$REPO/bot" || exit 2
echo "-- gofmt -l (silent = clean):"; gofmt -l .
echo "-- go vet:"; go vet ./... 2>&1 | head -10
echo "-- go test:"; go test ./... 2>&1 | tail -15
echo GATES_DONE
