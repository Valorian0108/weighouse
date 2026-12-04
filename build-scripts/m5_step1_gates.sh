#!/usr/bin/env bash
# M5 step 1 gates: bot fmt/vet/test + deploy.sh syntax check.
set -u
export PATH="$PATH:/home/user_realz/.local/go/bin:/home/user_realz/go/bin"
BOT="/mnt/c/Users/USER/computing  logic/gfeed/bot"
SCRIPTS="/mnt/c/Users/USER/computing  logic/gfeed/scripts"

echo "== gofmt check (bot) =="
OUT=$(cd "$BOT" && gofmt -l .)
if [ -n "$OUT" ]; then echo "UNFORMATTED:"; echo "$OUT"; else echo "clean"; fi

echo "== go vet =="
cd "$BOT" && go vet ./... && echo "vet OK"

echo "== go test ./... =="
cd "$BOT" && go test ./... 2>&1

echo "== deploy.sh syntax =="
bash -n "$SCRIPTS/deploy.sh" && echo "syntax OK"

echo "== fee_for_gw sanity =="
# shellcheck disable=SC1091
source <(grep -A1 '^fee_for_gw' "$SCRIPTS/deploy.sh")
echo "gw 5000000 -> $(fee_for_gw 5000000) ugnot (expect 6250)"
echo "gw 33000000 -> $(fee_for_gw 33000000) ugnot (expect 41250)"
echo "gw 1250000 -> $(fee_for_gw 1250000) ugnot (expect 1562)"
