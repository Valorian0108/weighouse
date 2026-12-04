#!/usr/bin/env bash
# Raw single simulate against Onyx to see the actual error text.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
REPO="/mnt/c/Users/USER/computing  logic/gfeed"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
printf '%s\n' "dev-only-testnet" | gnokey maketx addpkg \
  -pkgpath "gno.land/p/$NS/waag/feedmath/v0" \
  -pkgdir "$REPO/contracts/p/feedmath/v0" \
  -gas-fee "56250ugnot" -gas-wanted "45000000" \
  -simulate only \
  -chainid "onyx-1" -remote "https://rpc.onyx.testnets.gno.land:443" \
  -insecure-password-stdin alice 2>&1
