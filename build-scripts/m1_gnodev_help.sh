#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
gnodev local -h 2>&1 | head -100
echo "=== genesis prefunded accounts (from source, verified) ==="
grep -rn "test1" "$HOME/gno-src/gnovm/cmd/gnodev/" 2>/dev/null | grep -i "mnemonic\|alloc\|fund" | head -5
grep -rn "source bonus chronic" "$HOME/gno-src" --include="*.go" -l 2>/dev/null | head -5
