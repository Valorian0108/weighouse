#!/usr/bin/env bash
# raw RegisterSource simulate against oracle/v1 — full output, no filters
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
printf '%s\n' "dev-only-testnet" | gnokey maketx call \
  -pkgpath "gno.land/r/$NS/waag/oracle/v1" -func RegisterSource \
  -args kucoin -args GNOT -args g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0 \
  -gas-fee 25000ugnot -gas-wanted 20000000 -simulate only \
  -chainid onyx-1 -remote "$RPC" -insecure-password-stdin alice 2>&1 | head -40
echo "---- second attempt (same) ----"
sleep 5
printf '%s\n' "dev-only-testnet" | gnokey maketx call \
  -pkgpath "gno.land/r/$NS/waag/oracle/v1" -func RegisterSource \
  -args kucoin -args GNOT -args g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0 \
  -gas-fee 25000ugnot -gas-wanted 20000000 -simulate only \
  -chainid onyx-1 -remote "$RPC" -insecure-password-stdin alice 2>&1 | head -40
echo "---- control: same simulate against oracle/v0 (registered asset exists there) ----"
sleep 5
printf '%s\n' "dev-only-testnet" | gnokey maketx call \
  -pkgpath "gno.land/r/$NS/waag/oracle/v0" -func SetConfig \
  -args 300 -args 1000 -args 2 \
  -gas-fee 25000ugnot -gas-wanted 20000000 -simulate only \
  -chainid onyx-1 -remote "$RPC" -insecure-password-stdin alice 2>&1 | head -25
