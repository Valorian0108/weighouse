#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
echo "=== is gnodev alive? ==="
curl -s --max-time 3 http://127.0.0.1:26657/health || echo "RPC DOWN"
echo "=== raw simulate against local (expect 'already exists') ==="
printf '%s\n' "dev-only-testnet" | gnokey maketx addpkg \
  -pkgpath "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/m1/counter/v0" \
  -pkgdir "/mnt/c/Users/USER/computing  logic/gfeed/contracts/r/m1/counter/v0" \
  -gas-fee 3000000ugnot -gas-wanted 14000000 \
  -simulate only \
  -chainid dev -remote http://127.0.0.1:26657 \
  -insecure-password-stdin alice 2>&1 | tail -12
