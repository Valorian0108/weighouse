#!/usr/bin/env bash
# M4 increment 5a: kill-a-source drill (exit criterion 2, bot side), then
# launch the sustained unattended run (exit criterion 1) detached.
#
# Kill method: run one -once cycle with a NONEXISTENT key for kucoin.
# gnokey fails before signing -> kucoin records SUBMIT-ERR, while kraken
# and coingecko must still fetch AND submit (isolation), quorum holds at
# 2, exit code 0. This is a real failure mode (key problems are exactly
# what the O2 per-source keys are designed to contain).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"
ORACLE="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/oracle/v0"
BOT="/mnt/c/Users/USER/computing  logic/gfeed/bot"
FAILS=0
cd "$BOT" || exit 1

echo "=== A. kill-a-source drill: kucoin gets a nonexistent key ==="
OUT=$(GFEED_PASSWORD="dev-only-testnet" go run ./cmd/feeder -once \
  -keys "kucoin=nonexistent-key,kraken=feeder-kraken,coingecko=feeder-coingecko" 2>&1)
RC=$?
printf '%s\n' "$OUT"
echo "exit=$RC (0 = quorum still healthy at 2)"
if [ $RC -ne 0 ]; then echo "FAIL: cycle should exit 0 with 2 healthy sources"; FAILS=$((FAILS+1)); fi
if printf '%s\n' "$OUT" | grep -q "kucoin.*SUBMIT-ERR"; then echo "PASS: kucoin failure recorded as SUBMIT-ERR"
else echo "FAIL: no SUBMIT-ERR for kucoin"; FAILS=$((FAILS+1)); fi
if printf '%s\n' "$OUT" | grep -qE "kraken .*HEIGHT" && printf '%s\n' "$OUT" | grep -qE "coingecko .*HEIGHT"; then
  echo "PASS: kraken and coingecko still submitted (isolation holds)"
else echo "FAIL: healthy sources did not submit"; FAILS=$((FAILS+1)); fi
sleep 2
R=$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>/dev/null)
if printf '%s\n' "$R" | grep -q "ANSWERING"; then echo "PASS: feed still ANSWERING after source death"
else echo "FAIL: feed not ANSWERING"; FAILS=$((FAILS+1)); fi
printf '%s\n' "$R" | grep -E "published median|quorum:" | head -2

echo
echo "=== B. launch sustained run (detached, 60s interval) ==="
go build -o /tmp/gfeed-feeder ./cmd/feeder || exit 1
if [ -f /tmp/gfeed_feeder.pid ] && kill -0 "$(cat /tmp/gfeed_feeder.pid)" 2>/dev/null; then
  echo "already running (pid $(cat /tmp/gfeed_feeder.pid)); not starting a second one"
else
  GFEED_PASSWORD="dev-only-testnet" nohup /tmp/gfeed-feeder > /tmp/gfeed_feeder.log 2>&1 &
  echo $! > /tmp/gfeed_feeder.pid
  sleep 8
fi
PID=$(cat /tmp/gfeed_feeder.pid)
if kill -0 "$PID" 2>/dev/null; then echo "feeder running detached: pid $PID, log /tmp/gfeed_feeder.log"
else echo "FAIL: feeder died immediately"; tail -5 /tmp/gfeed_feeder.log; FAILS=$((FAILS+1)); fi
echo "--- first log lines ---"
head -5 /tmp/gfeed_feeder.log

echo
echo "############ RESULT ############"
if [ "$FAILS" = 0 ]; then echo "KILL DRILL PASSED; sustained run launched (pid $PID)"; else echo "$FAILS ASSERTIONS FAILED"; fi
exit "$FAILS"
