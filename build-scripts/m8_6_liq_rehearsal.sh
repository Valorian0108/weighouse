#!/usr/bin/env bash
# M8.6: simulate-only rehearsal of the EXACT m_call shape the watcher page
# sends for Liquidate (address arg + repay micro), signed by alice as an
# outside liquidator against the owner's red row. gnokey maketx call uses the
# same vm.m_call arg conversion Adena uses, so this proves the arg parsing
# before the owner's real signature. Broadcasts nothing.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
BANK="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1"
TARGET="g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n"
REPAY="59999"   # floor(119999/2), the app's own mirror
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m8_6_liq_rehearsal.log"
{
echo "=== M8.6 Liquidate m_call simulate rehearsal (alice -> owner vault) $(date '+%F %T %z') ==="
printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$BANK" -func Liquidate \
  -args "$TARGET" -args "$REPAY" \
  -gas-fee 25000ugnot -gas-wanted 20000000 -simulate only \
  -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin alice 2>&1 | head -20
} 2>&1 | tee -a "$LOG"
echo "REHEARSAL_DONE"
