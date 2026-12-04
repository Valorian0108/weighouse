#!/usr/bin/env bash
# runner: fix line endings, then run deploy.sh in place (so REPO resolves)
D="/mnt/c/Users/USER/computing  logic/gfeed/scripts/deploy.sh"
sed -i 's/\r$//' "$D"
chmod +x "$D"
bash "$D" "$@"
