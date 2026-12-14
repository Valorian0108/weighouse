#!/usr/bin/env bash
# Step 10 signature pass support: top up the OWNER'S connected Adena account
# (the M8.6 test wallet) with enough testnet GNOT to mint the 1 WUSD minimum
# in the borrower lane through Adena. v2 has no faucet, and the Onyx faucet
# 401s this machine, so the water comes from our own feeder keys: kucoin sends
# 32 GNOT and kraken 14, leaving each feeder well over 5 GNOT of gas for
# future demo cycles. TESTNET KEYS ONLY, fake money.
# Proven pattern from m8_6_topup.sh: simulate first, gw = suggested+10%,
# fee = gw*125/100000, keybase-lock retry, OK! rule.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="${GNOKEY_PW:-dev-only-testnet}"
TO="g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n"   # owner's connected Adena account
KU="feeder-kucoin"
KR="feeder-kraken"
AMT_KU="32000000ugnot"
AMT_KR="14000000ugnot"
LOG="/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs/bank_v2_step10_owner_fund.log"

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
send_one() { # from amount
  local from="$1" amt="$2" simout suggested gw fee out
  echo "-- $from -> $TO $amt"
  simout="$(_run_signed gnokey maketx send -to "$TO" -send "$amt" \
    -gas-fee 25000ugnot -gas-wanted 2000000 -simulate only \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$from")"
  suggested="$(_suggested "$simout")"
  if [ -z "$suggested" ]; then echo "!! SIMULATE FAILED:"; echo "$simout"; exit 1; fi
  gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
  echo "   sim: $(grep -E 'GAS USED' <<<"$simout" | head -1 | sed 's/^ *//')  -> gw $gw fee ${fee}ugnot"
  out="$(_run_signed gnokey maketx send -to "$TO" -send "$amt" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$from")"
  grep -E "OK!|HEIGHT:|TX HASH:|Error|Data:" <<<"$out" | cut -c1-300 | head -8
  if ! grep -q "OK!" <<<"$out"; then echo "!! send BROADCAST FAILED:"; echo "$out"; exit 1; fi
  sleep 2
}

{
echo "=== step 10 owner wallet top-up: $(date '+%F %T %z') ==="
echo "wallet before: $(balance "$TO")"
send_one "$KU" "$AMT_KU"
send_one "$KR" "$AMT_KR"
echo "wallet after:  $(balance "$TO")"
echo "kucoin after:  $(balance g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0)"
echo "kraken after:  $(balance g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh)"
echo "OK! owner wallet topped up with 46 GNOT for the Adena signature pass"
} 2>&1 | tee -a "$LOG"
echo OWNER_FUND_DONE
