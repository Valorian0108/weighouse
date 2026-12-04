#!/usr/bin/env bash
# Simulate-only SubmitPrice from feeder-kucoin on Onyx to measure gas.
# NEVER broadcasts (-simulate only). Price 45000 = $0.045000 in micro-USD.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v0"

printf '%s\n' "dev-only-testnet" | gnokey maketx call -pkgpath "$ORACLE" \
  -func SubmitPrice -args kucoin -args GNOT -args 45000 \
  -gas-wanted 20000000 -gas-fee 25000ugnot \
  -simulate only -chainid onyx-1 -remote "$RPC" \
  -insecure-password-stdin feeder-kucoin 2>&1
