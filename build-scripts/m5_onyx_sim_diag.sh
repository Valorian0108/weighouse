#!/usr/bin/env bash
# why did every onyx simulate fail? raw outputs, no filters.
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"

echo "== 0. RPC health =="
curl -sS --max-time 10 "$RPC/health" 2>&1 | head -3
echo ""
echo "== 1. raw simulate: feedmath/v0 (exists on chain -> expect 'already exists') =="
printf '%s\n' "dev-only-testnet" | gnokey maketx addpkg \
  -pkgpath "gno.land/p/$NS/waag/feedmath/v0" \
  -pkgdir "/mnt/c/Users/USER/computing  logic/gfeed/contracts/p/feedmath/v0" \
  -gas-fee 61875ugnot -gas-wanted 49500000 \
  -simulate only -chainid onyx-1 -remote "$RPC" \
  -insecure-password-stdin alice 2>&1 | head -30
echo ""
echo "== 2. raw simulate: oracle/v1 (new -> expect estimate) =="
printf '%s\n' "dev-only-testnet" | gnokey maketx addpkg \
  -pkgpath "gno.land/r/$NS/waag/oracle/v1" \
  -pkgdir "/mnt/c/Users/USER/computing  logic/gfeed/contracts/r/oracle/v1" \
  -gas-fee 165000ugnot -gas-wanted 132000000 \
  -simulate only -chainid onyx-1 -remote "$RPC" \
  -insecure-password-stdin alice 2>&1 | head -30
