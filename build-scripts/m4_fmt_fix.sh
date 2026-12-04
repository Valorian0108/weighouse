#!/usr/bin/env bash
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
cd "/mnt/c/Users/USER/computing  logic/gfeed/bot" || exit 1

echo "=== gofmt -w poll/watchdog_test.go ==="
gofmt -w poll/watchdog_test.go
echo "--- gofmt -l . (empty = clean) ---"
o=$(gofmt -l . 2>&1)
if [ -n "$o" ]; then echo "STILL NEEDS FMT:"; echo "$o"; F=1; else echo "clean"; F=0; fi

echo; echo "=== go vet ./... ==="
go vet ./... 2>&1 && V=0 || V=1
echo; echo "=== go build ./... ==="
go build ./... 2>&1 && B=0 || B=1
echo; echo "=== go test ./... -count=1 ==="
go test ./... -count=1 2>&1 && T=0 || T=1

echo; echo "=== SUMMARY fmt=$F vet=$V build=$B test=$T ==="
[ $F = 0 ] && [ $V = 0 ] && [ $B = 0 ] && [ $T = 0 ] && echo "ALL GATES GREEN" || echo "GATES FAILED"

echo; echo "=== run 2 undisturbed? ==="
pid=$(cat /tmp/gfeed_feeder.pid)
echo "pid $pid alive: $(kill -0 $pid 2>/dev/null && echo YES || echo NO)  cycles: $(grep -c 'cycle ' /tmp/gfeed_feeder.log)  below-quorum: $(grep -c 'BELOW-QUORUM' /tmp/gfeed_feeder.log)  sockets: $(ls -l /proc/$pid/fd 2>/dev/null | grep -c 'socket:')"
grep 'cycle ' /tmp/gfeed_feeder.log | tail -1 | cut -c1-150
