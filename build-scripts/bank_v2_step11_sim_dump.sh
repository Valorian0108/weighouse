#!/usr/bin/env bash
# Read-only: dump the FULL simulate output for both Step 11 packages so we can
# read STORAGE DELTA / STORAGE FEE / TOTAL TX COST, which the filtered deploy
# pass did not surface. Broadcasts nothing, spends nothing.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="${GNOROOT:-$HOME/gno-src}"
RPC="https://rpc.gno.land:443"; CHAINID="gnoland-1"
PW="${GNOKEY_PW:-dev-only-testnet}"; SIGNER="alice"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
REPO="/mnt/c/Users/USER/weighhouse-mainnet/gfeed"
fee_for_gw() { echo $(( $1 * 125 / 100000 )); }

dump() { # pkgpath pkgdir fallback-gw
  echo "==================== $1 ===================="
  printf '%s\n' "$PW" | gnokey maketx addpkg \
    -pkgpath "$1" -pkgdir "$2" \
    -gas-fee "$(fee_for_gw "$3")ugnot" -gas-wanted "$3" \
    -simulate only -chainid "$CHAINID" -remote "$RPC" \
    -insecure-password-stdin "$SIGNER" 2>&1
  echo "----- source bytes: $(cat "$2"/*.gno | wc -c) bytes across $(ls "$2"/*.gno | grep -v _test | wc -l) non-test files -----"
}
dump "gno.land/p/$NS/waag/cdpmath/v0" "$REPO/contracts/p/cdpmath/v0" 90000000
dump "gno.land/r/$NS/waag/bank/v2"    "$REPO/contracts/r/bank/v2"   400000000
echo STEP11_SIMDUMP_DONE
