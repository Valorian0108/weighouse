#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"

echo "=== WHAT TIME / HOW LONG UP ==="
date '+%Y-%m-%d %H:%M:%S %z'
uptime
echo "boot: $(uptime -s 2>/dev/null)"

echo
echo "=== /tmp contents (is everything really gone?) ==="
ls -la /tmp 2>/dev/null | head -30
echo "gfeed files in /tmp: $(ls /tmp 2>/dev/null | grep -c gfeed)"

echo
echo "=== any surviving feeder logs anywhere? ==="
find / -maxdepth 4 -name 'gfeed_feeder*.log' 2>/dev/null | head -10
echo "(end of search)"

echo
echo "=== gnodev state dir? (would the realm survive a restart?) ==="
for d in ~/.gnodev ~/.cache/gnodev ~/.local/share/gnodev; do
  if [ -d "$d" ]; then echo "FOUND $d:"; ls -la "$d" | head -10; else echo "absent: $d"; fi
done

echo
echo "=== processes ==="
echo "gnodev: $(pgrep -c gnodev 2>/dev/null || echo 0)"
echo "feeder: $(pgrep -fc gfeed-feeder 2>/dev/null || echo 0)"

echo
echo "=== is the RPC port open at all? ==="
curl -s -o /dev/null -w 'rpc 26657: HTTP %{http_code}\n' --max-time 5 http://127.0.0.1:26657/status || echo "rpc 26657: REFUSED (gnodev down)"

echo
echo "=== REPO INTACT? (Windows side, persistent) ==="
cd "/mnt/c/Users/USER/computing  logic/gfeed" 2>/dev/null && {
  echo "repo present"
  git log --oneline -3
  echo "dirty files: $(git status --porcelain | wc -l)"
} || echo "REPO MISSING"

echo
echo "=== go toolchain + gnokey still available? ==="
go version 2>&1 | head -1
which gnokey gnodev gnoweb 2>&1
echo "gno-src tag: $(cd ~/gno-src 2>/dev/null && git describe --tags 2>/dev/null || echo MISSING)"

echo
echo "=== feeder keys still present? ==="
gnokey list 2>&1 | head -12
