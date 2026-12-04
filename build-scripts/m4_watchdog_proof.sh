#!/usr/bin/env bash
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
cd "/mnt/c/Users/USER/computing  logic/gfeed/bot" || exit 1

echo "=== gofmt -l (empty = clean) ==="
o=$(gofmt -l . 2>&1); if [ -n "$o" ]; then echo "NEEDS FMT:"; echo "$o"; F=1; else echo clean; F=0; fi

echo; echo "=== go vet ./... ==="
go vet ./... 2>&1 && V=0 || V=1

echo; echo "=== go build ./... ==="
go build ./... 2>&1 && B=0 || B=1

echo; echo "=== go test ./... -count=1 ==="
go test ./... -count=1 2>&1 && T=0 || T=1

echo; echo "=== watchdog tests (verbose) ==="
go test ./poll/ -count=1 -run 'Watchdog' -v 2>&1 | grep -E '^(--- PASS|--- FAIL|ok|FAIL|panic)' | head -20

echo; echo "=== SUMMARY: fmt=$F vet=$V build=$B test=$T (0=pass) ==="
[ $F = 0 ] && [ $V = 0 ] && [ $B = 0 ] && [ $T = 0 ] && echo "ALL GATES GREEN" || echo "GATES FAILED"

echo
echo "=== RUN 2 STILL HEALTHY? (must not disturb it) ==="
pid=$(cat /tmp/gfeed_feeder.pid 2>/dev/null)
echo "pid $pid alive: $(kill -0 $pid 2>/dev/null && echo YES || echo NO)"
echo "cycles: $(grep -c 'cycle ' /tmp/gfeed_feeder.log)  below-quorum: $(grep -c 'BELOW-QUORUM' /tmp/gfeed_feeder.log)"
grep 'cycle ' /tmp/gfeed_feeder.log | tail -2 | cut -c1-150
echo "sockets held by run 2 (want 0 between cycles): $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"

echo
echo "=== LIVE PROOF the ALERT fires (separate binary, run 2 untouched) ==="
go build -o /tmp/gfeed-feeder-wdtest ./cmd/feeder || { echo "build failed"; exit 1; }
echo "--- forcing every source to fail (nonexistent keys), -alert-after 2, 2s interval ---"
export GFEED_PASSWORD='dev-only-testnet'
timeout 12 /tmp/gfeed-feeder-wdtest -interval 2s -alert-after 2 -alert-repeat 0 \
  -keys kucoin=no-such-key-a,kraken=no-such-key-b,coingecko=no-such-key-c \
  -simulate only 2>&1 | sed -E 's/SUBMIT-ERR\([^)]*\)/SUBMIT-ERR(...)/g' | cut -c1-230

echo
echo "--- recovery proof: 2 bad cycles then a real healthy one (-alert-after 2) ---"
timeout 40 /tmp/gfeed-feeder-wdtest -interval 3s -alert-after 2 -alert-repeat 0 \
  -keys kucoin=no-such-key-a,kraken=no-such-key-b,coingecko=feeder-coingecko \
  -simulate only 2>&1 | grep -E 'ALERT|RECOVERED|cycle ' | sed -E 's/SUBMIT-ERR\([^)]*\)/SUBMIT-ERR(...)/g' | cut -c1-200 | head -14

rm -f /tmp/gfeed-feeder-wdtest
echo
echo "(test binary removed; /tmp/gfeed-feeder was never touched)"
