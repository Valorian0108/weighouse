#!/usr/bin/env bash
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
cd "/mnt/c/Users/USER/computing  logic/gfeed/bot" || exit 1

echo "=== go version ==="
go version

echo
echo "=== gofmt -l (empty = clean) ==="
out=$(gofmt -l . 2>&1)
if [ -n "$out" ]; then echo "NEEDS FORMATTING:"; echo "$out"; FAIL_FMT=1; else echo "clean"; FAIL_FMT=0; fi

echo
echo "=== go vet ./... ==="
if go vet ./... 2>&1; then echo "vet OK"; FAIL_VET=0; else FAIL_VET=1; fi

echo
echo "=== go build ./... ==="
if go build ./... 2>&1; then echo "build OK"; FAIL_BUILD=0; else FAIL_BUILD=1; fi

echo
echo "=== go test ./... -count=1 ==="
if go test ./... -count=1 2>&1; then FAIL_TEST=0; else FAIL_TEST=1; fi

echo
echo "=== the new regression tests specifically (verbose) ==="
go test ./fetch/ ./poll/ -count=1 -run 'TestNewTransport|TestRetry|TestPoisonWrapsRetry|TestRunCycleWithRetry' -v 2>&1 | grep -E '^(=== RUN|--- PASS|--- FAIL|PASS|FAIL|ok|panic)' | head -40

echo
echo "=== SUMMARY ==="
echo "fmt=$FAIL_FMT vet=$FAIL_VET build=$FAIL_BUILD test=$FAIL_TEST  (0=pass)"
[ "$FAIL_FMT" = 0 ] && [ "$FAIL_VET" = 0 ] && [ "$FAIL_BUILD" = 0 ] && [ "$FAIL_TEST" = 0 ] && echo "ALL GATES GREEN" || echo "GATES FAILED"
