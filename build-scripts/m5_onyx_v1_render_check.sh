#!/usr/bin/env bash
# does the freshly deployed oracle/v1 render via query path? (read-only)
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
echo "== oracle/v1 render =="
gnokey query "vm/qrender" -remote "$RPC" -data "gno.land/r/$NS/waag/oracle/v1:" 2>&1 | head -16
echo ""
echo "== demo/v1 render =="
gnokey query "vm/qrender" -remote "$RPC" -data "gno.land/r/$NS/waag/demo/v1:" 2>&1 | head -8
