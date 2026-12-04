#!/usr/bin/env bash
# Read-only Onyx probe for the M7.5 live run. No transactions, no fees.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
BANK="gno.land/r/$NS/waag/bank/v1"
ALICE="$NS"
BOB="g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d"
POOL="g1f6pvfwccrpvrdegq2lyh459ny8daxfwj7lra7n"

echo "=== M7.5 read-only Onyx probe: $(date '+%F %T %z') ==="

echo; echo "-- alice GNOT:"
gnokey query "bank/balances/$ALICE" -remote "$RPC" 2>&1 | tail -2

echo; echo "-- demo-bob GNOT:"
gnokey query "bank/balances/$BOB" -remote "$RPC" 2>&1 | tail -2

echo; echo "-- pool GNOT (custody):"
gnokey query "bank/balances/$POOL" -remote "$RPC" 2>&1 | tail -2

echo; echo "-- oracle render (head):"
gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1 | head -14

echo; echo "-- bank render (head + borrowers):"
page=$(gnokey query "vm/qrender" -remote "$RPC" -data "$BANK:" 2>&1)
printf '%s\n' "$page" | head -22
printf '%s\n' "$page" | sed -n '/## Borrowers/,$p' | head -8
echo PROBE_DONE
