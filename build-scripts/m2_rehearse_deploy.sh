#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
D="/mnt/c/Users/USER/computing  logic/gfeed/scripts/deploy.sh"
sed -i 's/\r$//' "$D"; chmod +x "$D"
echo "############ LOCAL DEPLOY: feedmath + oracle (simulate then broadcast) ############"
bash "$D" local deploy 2>&1 | tail -45
