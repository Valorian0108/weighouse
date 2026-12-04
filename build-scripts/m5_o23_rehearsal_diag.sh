#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
RPC="http://127.0.0.1:26657"
echo "== alice balance on local gnodev =="
gnokey query bank/balances/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh -remote "$RPC" 2>&1
echo ""
echo "== full simulate output for feedmath addpkg =="
printf '%s\n' "dev-only-testnet" | gnokey maketx addpkg \
  -pkgpath "gno.land/p/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/feedmath/v0" \
  -pkgdir "/mnt/c/Users/USER/computing  logic/gfeed/contracts/p/feedmath/v0" \
  -gas-fee 3000000ugnot -gas-wanted 45000000 \
  -simulate only -chainid dev -remote "$RPC" \
  -insecure-password-stdin alice 2>&1 | head -25
echo ""
echo "== gnodev genesis accounts hint: test1 balance =="
gnokey query bank/balances/g1jg8mtutu9khhfwc46mrsq4jn5g92y3mf9m6zy2 -remote "$RPC" 2>&1 | head -4
