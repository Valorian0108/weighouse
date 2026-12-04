#!/usr/bin/env bash
# M4 increment 3: gates + live gnodev proof (dry run first, then real cycle).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"
ORACLE="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0"

echo "=== 1. bot gates ==="
cd "/mnt/c/Users/USER/computing  logic/gfeed/bot" || exit 1
gofmt -l .
gofmt -w .
gofmt -l . && echo "(fmt clean)"
go vet ./... && echo "vet clean"
go test ./... 2>&1 | tail -6

echo
echo "=== 2. gnodev readiness (real query probe, §13 lesson) ==="
alive=0
for i in 1 2 3; do
  if gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" >/dev/null 2>&1; then alive=1; break; fi
  sleep 2
done
if [ "$alive" != 1 ]; then
  echo "gnodev not answering; starting it..."
  nohup gnodev > /tmp/gnodev.log 2>&1 &
  echo $! > /tmp/gnodev.pid
  for i in $(seq 1 20); do
    sleep 2
    if gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" >/dev/null 2>&1; then alive=1; break; fi
  done
fi
if [ "$alive" != 1 ]; then echo "FATAL: gnodev never became ready"; tail -5 /tmp/gnodev.log; exit 1; fi
echo "gnodev ready; render state BEFORE:"
gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>/dev/null | grep -E "published median|GetPrice status|quorum:" | head -4

echo
echo "=== 3. feeder dry run (-once -simulate only) ==="
GFEED_PASSWORD="dev-only-testnet" go run ./cmd/feeder -once -simulate only
rc=$?
echo "dry-run exit=$rc"
if [ $rc -ne 0 ]; then echo "FATAL: dry run failed"; exit 1; fi

echo
echo "=== 4. feeder REAL single cycle (-once, live prices -> broadcast) ==="
GFEED_PASSWORD="dev-only-testnet" go run ./cmd/feeder -once
rc=$?
echo "live exit=$rc"

echo
echo "=== 5. render AFTER live cycle ==="
sleep 2
gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>/dev/null | grep -E "published median|GetPrice status|quorum:|FRESH|STALE|OUTLIER" | head -10

echo
echo "=== RESULT ==="
if [ $rc -eq 0 ]; then echo "FEEDER LIVE CYCLE OK (exit 0 = quorum healthy)"; else echo "FEEDER LIVE CYCLE FAILED"; fi
exit $rc
