#!/usr/bin/env bash
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
echo "=== status ==="
git status --short
git add -A
git -c user.name="valorian0108" commit -q -m "M2: deploy.sh wires feedmath+oracle (O8 order); gas-wanted guard + realistic fallbacks

- addpkg gas measured on gnodev: oracle realm ~82M (suggested 85.8M), feedmath ~36M
- never broadcast -gas-wanted 0 when a simulate fails (gnodev lazy-load can
  surface a spurious UnauthorizedError on first import touch)
- local rehearsal passed: 3 sources registered, honest median \$0.049050 published,
  wrong-key + unknown-source abort, outlier rejected without storing" 2>&1 | tail -2
echo "=== log ==="
git log --oneline | head -5
