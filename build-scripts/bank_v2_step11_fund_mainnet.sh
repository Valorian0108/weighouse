#!/usr/bin/env bash
# Bank v2 Step 11: fund the three MAINNET feeder keys from alice so the hosted
# Railway feeder can keep the gnoland-1 oracle ANSWERING around the clock.
# Owner approved funding from alice ("go", 2026-12-15, after the activation
# verify in ledger O82). REAL MAINNET GNOT.
#   9 GNOT per feeder = 800 SubmitPrice cycles at 11,250 ugnot = ~2.8 days at
#   a 5-minute cron, which carries past the hackathon deadline (Dec 18 01:00
#   UTC). Total spend 27 GNOT + send gas; alice keeps ~3.7 GNOT reserve.
# Proven pattern from bank_v2_step10_fund.sh: simulate first, gw = suggested
# +10%, fee = gw*125/100000, keybase-lock retry, OK! rule.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.gno.land:443"
CHAINID="gnoland-1"
PW="${GNOKEY_PW:-dev-only-testnet}"
FROM="alice"
AMOUNT="9000000ugnot"   # 9 GNOT per feeder
LOG="/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs/bank_v2_step11_fund_mainnet.log"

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

fund_one() { # name address
  local name="$1" to="$2" simout suggested gw fee out
  echo; echo "-- fund feeder-$name ($to) with $AMOUNT"
  echo "   before: $(balance "$to")"
  simout="$(_run_signed gnokey maketx send -to "$to" -send "$AMOUNT" \
    -gas-fee 25000ugnot -gas-wanted 2000000 -simulate only \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$FROM")"
  suggested="$(_suggested "$simout")"
  if [ -z "$suggested" ]; then echo "!! SIMULATE FAILED (not broadcasting):"; echo "$simout"; exit 1; fi
  gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
  echo "   sim: $(grep -E 'GAS USED' <<<"$simout" | head -1 | sed 's/^ *//')  -> gw $gw fee ${fee}ugnot"
  out="$(_run_signed gnokey maketx send -to "$to" -send "$AMOUNT" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$FROM")"
  grep -E "OK!|HEIGHT:|TX HASH:|Error|Data:" <<<"$out" | cut -c1-300 | head -8
  if ! grep -q "OK!" <<<"$out"; then echo "!! send BROADCAST FAILED (full output):"; echo "$out"; exit 1; fi
  sleep 2
  echo "   after:  $(balance "$to")"
}

{
echo "=== bank v2 step 11 MAINNET feeder funding: alice -> 3 feeders, 9 GNOT each · $(date '+%F %T %z') ==="
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
echo "alice before: $(balance "$NS")"
fund_one coingecko g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw
fund_one kraken    g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh
fund_one kucoin    g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0
echo; echo "alice after:  $(balance "$NS")"
echo "OK! all three mainnet feeders funded with 9 GNOT each from alice"
} 2>&1 | tee -a "$LOG"
echo STEP11_FUND_MAINNET_DONE
