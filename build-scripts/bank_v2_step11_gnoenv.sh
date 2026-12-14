#!/usr/bin/env bash
# Read-only environment facts needed to build the Railway feeder image:
# gnokey version, how it links (static vs dynamic -> can we copy the binary?),
# the gno-src commit to pin, the module path, and the Go toolchain version.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
echo "=== gnokey version ==="; gnokey --version 2>&1 | head -3
echo "=== which gnokey ==="; command -v gnokey
echo "=== ldd gnokey (dynamic deps) ==="; ldd "$(command -v gnokey)" 2>&1 | head -8
echo "=== gno-src commit / tag ==="
if cd "$HOME/gno-src" 2>/dev/null; then
  git rev-parse --short HEAD 2>&1
  git describe --tags 2>&1 | head -1
  head -1 go.mod 2>/dev/null
fi
echo "=== go version ==="; go version 2>&1
echo "=== feeder go.mod ==="; head -5 /mnt/c/Users/USER/weighhouse-mainnet/gfeed/bot/go.mod 2>&1
echo GNOENV_FACTS_DONE
