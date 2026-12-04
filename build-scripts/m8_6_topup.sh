#!/usr/bin/env bash
# M8.6 A1 top-up: alice -> fresh test wallet, 8 GNOT.
# Proven pattern from gfeed/scripts/demo_flow_onyx.sh (M5): simulate first,
# gw = suggested+10%, fee = gw*125/100000, keybase-lock retry, OK! rule.
# Receipt: gfeed-runs/m8_6_topup.log
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
TO="g1kyhz2wtpvjd3quhs4c28pe46zt39qqzvrg0g0n"
AMOUNT="8000000ugnot"   # 8 GNOT: 5 collateral + gas headroom for ~8 signed txs
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m8_6_topup.log"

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

{
echo "=== M8.6 A1 top-up: alice -> $TO  $AMOUNT · $(date '+%F %T %z') ==="
simout="$(_run_signed gnokey maketx send -to "$TO" -send "$AMOUNT" \
  -gas-fee 25000ugnot -gas-wanted 2000000 -simulate only \
  -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin alice)"
suggested="$(_suggested "$simout")"
if [ -z "$suggested" ]; then echo "!! SIMULATE FAILED:"; echo "$simout"; exit 1; fi
gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
echo "   sim: $(grep -E 'GAS USED' <<<"$simout" | head -1 | sed 's/^ *//')  -> gw $gw fee ${fee}ugnot"
out="$(_run_signed gnokey maketx send -to "$TO" -send "$AMOUNT" \
  -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
  -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin alice)"
grep -E "OK!|HEIGHT:|TX HASH:|Error|Data:" <<<"$out" | cut -c1-300 | head -8
if ! grep -q "OK!" <<<"$out"; then echo "!! send BROADCAST FAILED (full output):"; echo "$out"; exit 1; fi
} 2>&1 | tee -a "$LOG"
echo "TOPUP_DONE"
