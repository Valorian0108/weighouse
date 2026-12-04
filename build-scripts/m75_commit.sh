#!/usr/bin/env bash
set -uo pipefail
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
git status --porcelain
git add bot/watch bot/cmd/watcher
git commit -m 'M7.5 DONE: liquidation-watcher bot (bot/watch + cmd/watcher) lands a live Onyx liquidation - HEIGHT 1557577 TX UJPhfT1nNHg8GEr1Yoi/2Vmng/HdFHp0xQiWON0kn8c= verified=true; gnodev rehearsal CLEAN 0 failed checks; 15 unit tests green; -simulate subcommand flag-position fix with position-asserting test'
git log --oneline -2
echo COMMIT_DONE
