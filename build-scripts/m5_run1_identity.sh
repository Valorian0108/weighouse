#!/usr/bin/env bash
echo "===== 1. binary identity ====="
ls -la "$HOME/gfeed-feeder-onyx"
echo "--- repo state (bot must be untouched since fa7551b) ---"
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
export PATH="$HOME/.local/go/bin:$PATH"
git log --oneline -3 -- bot/
git status --short bot/
echo "--- fa7551b commit time (binary must be newer) ---"
git log -1 --format='%ci %h' fa7551b
echo "--- does the running binary contain the keep-alive fix? (fetch pkg source check) ---"
grep -n "DisableKeepAlives" bot/fetch/*.go | head -5

echo ""
echo "===== 2. live socket check (between cycles, expect 0 feeder sockets) ====="
date '+%T'
ss -tnp 2>/dev/null | grep -c feeder || true
ss -tnp 2>/dev/null | grep feeder | head -5 || true

echo ""
echo "===== 3. feeder child processes (no leaked gnokey) ====="
ps --ppid 26444 -o pid,etime,cmd 2>/dev/null || echo "no children"
ps aux 2>/dev/null | grep -c "[g]nokey" || true
