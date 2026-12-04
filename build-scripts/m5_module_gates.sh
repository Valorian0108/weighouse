#!/usr/bin/env bash
# Bot gates after module rename to github.com/Valorian0108/the_waag/bot
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
cd "/mnt/c/Users/USER/computing  logic/gfeed/bot" || exit 2
echo "-- gofmt -l (silent = clean):"; gofmt -l .
echo "-- go vet:"; go vet ./... 2>&1 | head -5
echo "-- go test:"; go test ./... 2>&1 | tail -8
echo BOT_GATES_DONE
