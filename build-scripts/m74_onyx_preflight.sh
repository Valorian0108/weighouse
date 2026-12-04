#!/usr/bin/env bash
# M7.4 Onyx pre-flight: read-only queries only, zero cost.
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
exec > >(tee "$RUNS/m74_onyx_preflight.log") 2>&1

echo "=== M7.4 Onyx pre-flight: $(date '+%F %T %z') ==="

echo; echo "== alice balance (deploy signer; needs ~6 GNOT headroom) =="
gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | head -3

echo; echo "== oracle v1 live state (first 14 lines of dashboard) =="
gnokey query "vm/qrender" -data "gno.land/r/$NS/waag/oracle/v1:" -remote "$RPC" 2>&1 | head -14

echo; echo "== bank path must NOT exist yet (expect 'package not found' or empty) =="
gnokey query "vm/qrender" -data "gno.land/r/$NS/waag/bank/v1:" -remote "$RPC" 2>&1 | head -4

echo; echo "== lendmath path must NOT exist yet =="
gnokey query "vm/qeval" -data "gno.land/p/$NS/waag/lendmath/v0" -remote "$RPC" 2>&1 | head -4

echo PREFLIGHT_DONE
