#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
echo "=== maketx addpkg flags ==="
gnokey maketx addpkg -h 2>&1 | sed -n '1,40p'
echo "=== maketx call flags ==="
gnokey maketx call -h 2>&1 | sed -n '1,40p'
