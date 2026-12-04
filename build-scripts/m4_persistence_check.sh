#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"

echo "=== does gnodev persist state at all? (primary source: its own flags) ==="
gnodev local --help 2>&1 | grep -iE 'data|dir|db|persist|store|genesis|reset' | head -20
echo "--- all flags ---"
gnodev local --help 2>&1 | sed -n '1,60p'

echo
echo "=== where does the source say state lives? ==="
grep -rn 'DataDir\|dataDir\|data-dir' ~/gno-src/contribs/gnodev/*.go 2>/dev/null | head -12

echo
echo "=== does the HOME dir persist across WSL restarts? (proof: our keys survived) ==="
echo "keys dir: $(ls -la ~/.gno/keys 2>/dev/null | head -3 | tail -1)"
echo "gno-src still at tag: $(cd ~/gno-src && git describe --tags)"
echo "HOME files older than today (i.e. survived the reboot):"
find ~ -maxdepth 1 -not -newermt '2026-11-26' -printf '  %TY-%Tm-%Td %p\n' 2>/dev/null | head -12
