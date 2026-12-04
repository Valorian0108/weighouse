#!/usr/bin/env bash
# M5 step 2 verification: what actually landed on Onyx, what it cost, is it enabled?
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
P="gno.land/p/$NS/waag/feedmath/v0"
R="gno.land/r/$NS/waag/oracle/v0"

echo "== vm/qfile feedmath (expect gnomod + files listed) =="
gnokey query vm/qfile -remote "$RPC" -data "$P/gno.mod" 2>&1 | head -3

echo "== vm/qfile oracle =="
gnokey query vm/qfile -remote "$RPC" -data "$R/gno.mod" 2>&1 | head -3

echo "== render probe (enabled?) =="
gnokey query vm/qrender -remote "$RPC" -data "$R:" 2>&1 | head -8

echo "== alice balance (pre-deploy was 53.4549 GNOT) =="
gnokey query bank/balances -remote "$RPC" -data "$NS" 2>&1 | head -10
