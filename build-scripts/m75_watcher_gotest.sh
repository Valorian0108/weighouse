#!/usr/bin/env bash
# M7.5 gate 1: watcher bot gofmt + vet + go test (bot module).
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
BOT="/mnt/c/Users/USER/computing  logic/gfeed/bot"
exec > >(tee "$RUNS/m75_watcher_gotest.log") 2>&1

echo "=== M7.5 watcher go gates: $(date '+%F %T %z') ==="
cd "$BOT" || exit 1

echo "== gofmt -l (empty = clean) =="
gofmt -l ./watch ./cmd/watcher
echo "== gofmt -w then re-check =="
gofmt -w ./watch ./cmd/watcher
gofmt -l ./watch ./cmd/watcher
echo "gofmt done"

echo; echo "== go vet =="
go vet ./watch/... ./cmd/watcher/... && echo "vet OK"

echo; echo "== go build =="
go build ./... && echo "build OK"

echo; echo "== go test (whole bot module: watch + existing packages) =="
go test ./... 2>&1
echo "go test exit: $?"
echo WATCHER_GO_GATES_DONE
