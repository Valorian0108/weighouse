#!/usr/bin/env bash
# Step 10 walkthrough support: freshen the Onyx feed so the owner can finish
# the Adena signature pass. The Step 10 flow runs ended near height 1846703;
# the oracle's staleness window is 300 blocks, so the feed is frozen again and
# Mint refuses with "feed is frozen". Both feeders re-submit the CURRENT median
# (0 percent deviation, inside the 10 percent guard), which restores ANSWERING
# without moving the price. Read-only otherwise. TESTNET KEYS ONLY.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"; CHAINID="onyx-1"
PW="${GNOKEY_PW:-dev-only-testnet}"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
BANK="gno.land/r/$NS/waag/bank/v2"
GW=20000000; FEE=25000ugnot
LOG="/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs/bank_v2_step10_feed_freshen.log"
FAILS=0

median_now() {
  gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 \
    | awk '/published median/ {gsub(/[()]/,"",$4); print $4; exit}'
}
feed_status() {
  gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 \
    | awk '/GetPrice status/ {$1=""; $2=""; print; exit}' | tr -s ' '
}
bc_call() { # signer pkg func [send] args...
  local signer="$1" pkg="$2" func="$3" send="$4"; shift 4
  local argstr=""; local a
  for a in "$@"; do argstr="$argstr -args $a"; done
  local sendflag=""
  [ -n "$send" ] && sendflag="-send $send"
  local out
  out="$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $sendflag $argstr \
      -gas-wanted $GW -gas-fee $FEE \
      -chainid $CHAINID -remote "$RPC" -insecure-password-stdin "$signer" 2>&1)"
  printf '%s\n' "$out" | grep -E "OK!|TX HASH|HEIGHT|Error|panic|refused" | head -5 | sed 's/^/   tx: /'
  BOUT="$out"
}

{
echo "=== step 10 feed freshen: $(date '+%F %T %z') ==="
echo "before: status $(feed_status), median $(median_now)"
P="$(median_now)"
[ -n "$P" ] || { echo "FATAL: no median"; exit 1; }
for feeder in feeder-kucoin feeder-coingecko feeder-kraken; do
  src="${feeder#feeder-}"
  bc_call "$feeder" "$ORACLE" SubmitPrice "" "$src" GNOT "$P"
  grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] $feeder submit"; FAILS=$((FAILS+1)); }
done
sleep 2
echo "after:  status $(feed_status), median $(median_now)"
grep -q "ANSWERING" <<<"$(feed_status)" || { echo "  [FAIL] feed still not ANSWERING"; FAILS=$((FAILS+1)); }
[ "$FAILS" -eq 0 ] && echo "OK! feed fresh at median $P; Mint is open again for the owner's wallet"
} 2>&1 | tee -a "$LOG"
echo FEED_FRESHEN_DONE
