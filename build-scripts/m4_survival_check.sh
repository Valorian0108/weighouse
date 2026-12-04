#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"

echo "=== NOW / BOOT ==="
date '+%Y-%m-%d %H:%M:%S %z'
echo "boot: $(uptime -s 2>/dev/null)"

echo
echo "=== REPO (Windows side, should be persistent) ==="
cd "/mnt/c/Users/USER/computing  logic/gfeed" && {
  git log --oneline -2
  echo "dirty files: $(git status --porcelain | wc -l)"
  echo "origin: $(git remote get-url origin)"
}

echo
echo "=== FEEDER KEYS (WSL home, should have survived) ==="
gnokey list 2>&1

echo
echo "=== TOOLCHAIN ==="
go version 2>&1 | head -1
for b in gnodev gnokey gnoweb; do printf '%s: %s\n' "$b" "$(which $b 2>/dev/null || echo MISSING)"; done
echo "gno-src tag: $(cd ~/gno-src && git describe --tags 2>/dev/null || echo MISSING)"

echo
echo "=== HOME SURVIVED THE REBOOT? (files older than today) ==="
find ~ -maxdepth 1 -not -newermt '2026-11-26' 2>/dev/null | head -10

echo
echo "=== gnodev STATE: in-memory or on-disk? (primary source grep) ==="
grep -rn 'in-memory\|inmemory\|memstore' ~/gno-src/contribs/gnodev/app.go 2>/dev/null | head -5
grep -c 'data-dir\|datadir' <(gnodev local --help 2>&1) | xargs echo "data-dir flags in gnodev local help:"

echo
echo "=== RPC / PROCESSES (confirm all down) ==="
curl -s -o /dev/null -w 'rpc: HTTP %{http_code}\n' --max-time 4 http://127.0.0.1:26657/status 2>/dev/null || echo "rpc: REFUSED"
echo "gnodev procs: $(pgrep -c gnodev 2>/dev/null || echo 0)   feeder procs: $(pgrep -fc gfeed-feeder 2>/dev/null || echo 0)"

echo
echo "=== ANY OLD LOGS ANYWHERE ON DISK (last sweep, both filesystems) ==="
find ~ /mnt/c/Users/USER/"computing  logic" -maxdepth 3 -name '*feeder*.log' 2>/dev/null | head
echo "(end)"
