#!/usr/bin/env bash
# M8.6 Phase C crash: publish median 43108 -> 39012 (-9.50%, inside the 10%
# deviation guard) via three direct SubmitPrice calls from the feeder keys,
# the exact M7.5 method (m75_onyx_live.log step 4). One step is enough here:
# owner HF 1.07 x 0.905 = 0.97 -> LIQUIDATABLE.
# Owner-approved in chat 2026-12-03. Receipt:
# gfeed-runs/m8_6_crash.log
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
ORACLE="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1"
BANK="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1"
P2="39012"   # 0.905 x 43108, floored; -9.50% from the fresh median
LOG="/mnt/c/Users/USER/computing  logic/gfeed-runs/m8_6_crash.log"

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
call_tx() { # key pkg func [args...]
  local key="$1" pkg="$2" fn="$3"; shift 3
  local args=() a simout suggested gw fee out
  for a in "$@"; do args+=(-args "$a"); done
  simout="$(_run_signed gnokey maketx call -pkgpath "$pkg" -func "$fn" "${args[@]}" \
    -gas-fee 25000ugnot -gas-wanted 20000000 -simulate only \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  suggested="$(_suggested "$simout")"
  if [ -z "$suggested" ]; then echo "!! SIMULATE FAILED for $fn:"; echo "$simout"; exit 1; fi
  gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
  echo "   sim: $(grep -E 'GAS USED' <<<"$simout" | head -1 | sed 's/^ *//')  -> gw $gw fee ${fee}ugnot"
  out="$(_run_signed gnokey maketx call -pkgpath "$pkg" -func "$fn" "${args[@]}" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  grep -E "OK!|HEIGHT:|TX HASH:|STORAGE FEE:|EVENTS:|Error|Data:" <<<"$out" | cut -c1-400 | head -14
  if ! grep -q "OK!" <<<"$out"; then echo "!! $fn BROADCAST FAILED (full output):"; echo "$out"; exit 1; fi
}

{
echo "=== M8.6 crash cycle: median 43108 -> $P2 (-9.50%) · $(date '+%F %T %z') ==="
for pair in "kucoin:feeder-kucoin" "kraken:feeder-kraken" "coingecko:feeder-coingecko"; do
  src="${pair%%:*}"; key="${pair##*:}"
  echo "-- $src submits $P2"
  call_tx "$key" "$ORACLE" SubmitPrice "$src" GNOT "$P2"
done
echo; echo "== wait 2 blocks for the median to republish =="
sleep 15
echo; echo "== oracle render: expect median $P2 ANSWERING =="
gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 | head -14
echo; echo "== bank borrowers: expect the owner row LIQUIDATABLE ~0.97 =="
gnokey query vm/qrender -remote "$RPC" -data "$BANK:" 2>&1 | grep -A4 "## Borrowers"
} 2>&1 | tee -a "$LOG"
echo "CRASH_DONE"
