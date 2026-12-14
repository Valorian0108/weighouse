#!/usr/bin/env bash
# Bank v2 Step 10: fund demo-bob on Onyx. The Onyx faucet returned HTTP 401
# "unable to verify IP request, invalid number of requests" for this machine
# (receipt: browser network log, both POSTs to faucet.onyx.testnets.gno.land),
# so the water comes from our own testnet key instead: feeder-kucoin holds
# 97.48 GNOT and only needs ~0.025 GNOT of gas per price submission. Sends
# 60 GNOT to demo-bob, leaving the feeder ~37 GNOT. TESTNET KEYS ONLY.
# Proven pattern from m8_6_topup.sh: simulate first, gw = suggested+10%,
# fee = gw*125/100000, keybase-lock retry, OK! rule.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="${GNOKEY_PW:-dev-only-testnet}"
FROM="feeder-kucoin"
TO="g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d"   # demo-bob
AMOUNT="60000000ugnot"                            # 60 GNOT
LOG="/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs/bank_v2_step10_fund.log"

fee_for_gw() { echo $(( $1 * 125 / 100000 )); }
_run_signed() {
  local attempt out
  for attempt in 1 2 3 4 5 6; do
    out="$(printf '%s\n' "$PW" | "$@" 2>&1 || true)"
    if ! grep -q "resource temporarily unavailable" <<<"$out"; then
      printf '%s\n' "$out"; return 0
    fi
    echo "   (keybase DB busy; retry $attempt in 3s)" >&2
    sleep 3
  done
  printf '%s\n' "$out"; return 1
}
_suggested() {
  local s
  s="$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$1" | grep -oE '[0-9]+$' || true)"
  if [ -z "$s" ]; then s="$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$1" | grep -oE '[0-9]+$' || true)"; fi
  echo "$s"
}
balance() { gnokey query "bank/balances/$1" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1; }

{
echo "=== bank v2 step 10 fund: $FROM -> $TO $AMOUNT · $(date '+%F %T %z') ==="
echo "bob before:     $(balance "$TO")"
echo "kucoin before:  $(balance g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0)"
simout="$(_run_signed gnokey maketx send -to "$TO" -send "$AMOUNT" \
  -gas-fee 25000ugnot -gas-wanted 2000000 -simulate only \
  -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$FROM")"
suggested="$(_suggested "$simout")"
if [ -z "$suggested" ]; then echo "!! SIMULATE FAILED:"; echo "$simout"; exit 1; fi
gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
echo "   sim: $(grep -E 'GAS USED' <<<"$simout" | head -1 | sed 's/^ *//')  -> gw $gw fee ${fee}ugnot"
out="$(_run_signed gnokey maketx send -to "$TO" -send "$AMOUNT" \
  -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
  -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$FROM")"
grep -E "OK!|HEIGHT:|TX HASH:|Error|Data:" <<<"$out" | cut -c1-300 | head -8
if ! grep -q "OK!" <<<"$out"; then echo "!! send BROADCAST FAILED (full output):"; echo "$out"; exit 1; fi
sleep 2
echo "bob after:      $(balance "$TO")"
echo "kucoin after:   $(balance g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0)"
echo "OK! demo-bob funded with 60 GNOT on Onyx from feeder-kucoin"
} 2>&1 | tee -a "$LOG"
echo STEP10_FUND_DONE
