#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$PATH"
cd "/mnt/c/Users/USER/computing  logic/gfeed/bot" || exit 1
echo "=== gofmt ==="
gofmt -l .
gofmt -w .
gofmt -l . && echo "(clean)"
echo "=== go vet ==="
go vet ./... && echo "vet clean"
echo "=== go test ==="
go test ./... 2>&1 | tail -5
echo
echo "=== LIVE quote run (real APIs, signs nothing) ==="
go run ./cmd/quote
