#!/usr/bin/env bash
# m5_demo_flow_onyx.sh — the O14 demo flow against LIVE Onyx.
#
# Story it tells, with real tx hashes at every step:
#   0-1. a citizen key (demo-bob) is created and funded by alice (1 GNOT)
#   2-3. sanity renders: oracle ANSWERING, demo vault empty
#   4-6. alice deposits 500 mock GNOT, demo-bob 250 — positions open at the
#        LIVE published median; dashboard shows both valued in USD
#   7-10. DEVIATION GUARD: alice registers a 4th source "outlier" keyed to
#        demo-bob; demo-bob submits median+20% — tx succeeds but the oracle
#        REJECTS the price (rejected=1, median untouched)
#   11-12. demo-bob withdraws (realized pnl event); alice stays open
#   13. closing renders + balance accounting
#
# Every state-changing tx: `-simulate only` FIRST, then broadcast with
# gw = suggested+10%, fee = gw x 125 / 100000 (the measured Onyx formula).
# Success rule: literal "OK!" in output (exit codes not trusted, §13).
# The stale-feed/FROZEN demonstration is a SEPARATE window (needs the feeder
# paused ~28 min for 300 blocks) — not part of this script.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v0"
DEMO="gno.land/r/$NS/waag/demo/v0"
BOBKEY="demo-bob"
BOUNTY="1000000ugnot"   # 1 GNOT — covers demo-bob's ~3 txs + storage

fee_for_gw() { echo $(( $1 * 125 / 100000 )); }

step() { echo ""; echo "================ $* ================"; date '+%F %T %z'; }

render() { # pkgpath [subpath]
  gnokey query "vm/qrender" -remote "$RPC" -data "$1:${2:-}" 2>&1
}

balance() {
  gnokey query "bank/balances/$1" -remote "$RPC" 2>&1 | grep -E "data:|Error" || true
}

# suggested-gas extractor shared by call_tx/send_tx
_suggested() {
  local s
  s="$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$1" | grep -oE '[0-9]+$' || true)"
  if [ -z "$s" ]; then s="$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$1" | grep -oE '[0-9]+$' || true)"; fi
  echo "$s"
}

# gnokey's keybase DB is single-writer: while the live feeder bot signs its
# own submissions, a concurrent gnokey fails with "resource temporarily
# unavailable". Retry every SIGNED invocation until the lock frees.
_run_signed() {
  local attempt out
  for attempt in 1 2 3 4 5 6; do
    out="$(printf '%s\n' "$PW" | "$@" 2>&1 || true)"
    if ! grep -q "resource temporarily unavailable" <<<"$out"; then
      printf '%s\n' "$out"; return 0
    fi
    echo "   (keybase DB busy - feeder is signing; retry $attempt in 3s)" >&2
    sleep 3
  done
  printf '%s\n' "$out"; return 1
}

call_tx() { # key pkgpath func [args...]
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

send_tx() { # fromkey toaddr amount
  local key="$1" to="$2" amount="$3" simout suggested gw fee out
  simout="$(_run_signed gnokey maketx send -to "$to" -send "$amount" \
    -gas-fee 25000ugnot -gas-wanted 2000000 -simulate only \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  suggested="$(_suggested "$simout")"
  if [ -z "$suggested" ]; then echo "!! SIMULATE FAILED for send:"; echo "$simout"; exit 1; fi
  gw=$(( suggested + suggested / 10 )); fee="$(fee_for_gw "$gw")"
  echo "   sim: $(grep -E 'GAS USED' <<<"$simout" | head -1 | sed 's/^ *//')  -> gw $gw fee ${fee}ugnot"
  out="$(_run_signed gnokey maketx send -to "$to" -send "$amount" \
    -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
    -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin "$key")"
  grep -E "OK!|HEIGHT:|TX HASH:|Error|Data:" <<<"$out" | cut -c1-300 | head -8
  if ! grep -q "OK!" <<<"$out"; then echo "!! send BROADCAST FAILED (full output):"; echo "$out"; exit 1; fi
}

step "0. citizen key: ensure $BOBKEY exists"
if gnokey list 2>/dev/null | awk -v k="$BOBKEY" '$2==k {found=1} END {exit !found}'; then
  echo "key already present"
else
  printf '%s\n%s\n' "$PW" "$PW" | gnokey add "$BOBKEY" -insecure-password-stdin 2>&1 | grep -vE "^$" | head -10
fi
# gnokey add can hold the keybase DB lock briefly after exit ("resource
# temporarily unavailable" on the next list) — retry the parse, never guess.
BOBADDR=""
for _try in 1 2 3 4 5; do
  BOBADDR="$(gnokey list 2>/dev/null | awk -v k="$BOBKEY" '$2==k {for(i=1;i<=NF;i++) if($i=="addr:") print $(i+1)}' | head -1)"
  [ -n "$BOBADDR" ] && break
  sleep 1
done
echo "demo-bob address: $BOBADDR"
if [ -z "$BOBADDR" ]; then echo "!! could not resolve demo-bob address"; exit 1; fi

step "1. fund demo-bob: alice sends 1 GNOT (only if unfunded)"
BAL="$(gnokey query "bank/balances/$BOBADDR" -remote "$RPC" 2>&1)"
if grep -q '"data": ""' <<<"$BAL" || grep -q 'data: ""' <<<"$BAL"; then
  send_tx alice "$BOBADDR" "$BOUNTY"
else
  echo "already funded:"; grep -E "data:" <<<"$BAL" || true
fi
echo "demo-bob balance now: $(balance "$BOBADDR")"

step "2. oracle sanity render (expect ANSWERING, 3/3 fresh)"
render "$ORACLE" | head -14

step "3. demo vault render BEFORE deposits (expect empty/help)"
render "$DEMO" | head -30

step "4. alice deposits 500 mock GNOT (500000000 ugnot)"
call_tx alice "$DEMO" Deposit 500000000

step "5. demo-bob deposits 250 mock GNOT (250000000 ugnot)"
call_tx "$BOBKEY" "$DEMO" Deposit 250000000

step "6. demo vault render AFTER deposits (expect 2 positions, live USD values)"
render "$DEMO"

step "7. compute outlier price = published median + 20%"
MEDRAW="$(render "$ORACLE" | grep -oE 'published median: [^ ]+ +\(([0-9]+) raw\)' | grep -oE '\([0-9]+ raw\)' | grep -oE '[0-9]+' | head -1)"
if [ -z "$MEDRAW" ]; then echo "!! could not read published median"; exit 1; fi
OUTLIER=$(( MEDRAW * 12 / 10 ))
echo "median raw=$MEDRAW outlier=$OUTLIER (+20%, deviation limit is 10% -> must be REJECTED)"

step "8. alice registers source 'outlier' keyed to demo-bob"
call_tx alice "$ORACLE" RegisterSource outlier GNOT "$BOBADDR"

step "9. demo-bob submits the outlier price (tx succeeds; oracle rejects the number)"
call_tx "$BOBKEY" "$ORACLE" SubmitPrice outlier GNOT "$OUTLIER"

step "10. oracle render AFTER outlier (expect outlier row rejected=1, median unchanged)"
render "$ORACLE"

step "11. demo-bob withdraws (realized pnl event; feed answering)"
call_tx "$BOBKEY" "$DEMO" Withdraw

step "12. demo vault FINAL render (expect 1 open position: alice 500)"
render "$DEMO"

step "13. closing balance accounting"
echo "alice:      $(balance "$NS")"
echo "demo-bob:   $(balance "$BOBADDR")"

echo ""
echo "== demo flow complete =="
