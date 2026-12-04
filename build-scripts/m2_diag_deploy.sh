#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
PW="dev-only-testnet"

echo "=== 1. is feedmath now on the local chain? ==="
gnokey query "vm/qfile" -remote "$RPC" -data "gno.land/p/$NS/feedmath/v0" 2>&1 | head -3

echo "=== 2. is avl/v0 on the local chain? (oracle imports it) ==="
gnokey query "vm/qfile" -remote "$RPC" -data "gno.land/p/nt/avl/v0" 2>&1 | head -3

echo "=== 3. is a simple stdlib-ish example present? grc20 ==="
gnokey query "vm/qfile" -remote "$RPC" -data "gno.land/p/nt/grc20/v0" 2>&1 | head -3

echo "=== 4. manual oracle addpkg simulate, FULL output ==="
printf '%s\n' "$PW" | gnokey maketx addpkg \
  -pkgpath "gno.land/r/$NS/oracle/v0" -pkgdir "$REPO/contracts/r/oracle/v0" \
  -gas-fee 3000000ugnot -gas-wanted 60000000 \
  -simulate only \
  -chainid dev -remote "$RPC" \
  -insecure-password-stdin alice 2>&1 | head -40

echo "=== 5. gnodev log tail (look for the real reject reason) ==="
tail -30 /tmp/gnodev.log 2>/dev/null || echo "(no log)"
