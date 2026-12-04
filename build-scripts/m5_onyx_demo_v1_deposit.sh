#!/usr/bin/env bash
# demo v1 go-live: verify oracle/v1 ANSWERING with a published median, then
# alice deposits 500 mock GNOT (Deposit panics while REFUSING — proven in the
# staleness demo — so the check gates the spend). Simulate-first per §0.1 #6.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
CHAINID="onyx-1"
PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE1="gno.land/r/$NS/waag/oracle/v1"
DEMO1="gno.land/r/$NS/waag/demo/v1"
fee_for_gw() { echo $(( $1 * 125 / 100000 )); }

# keybase DB is single-writer; the live feeder signs every cycle — retry (§13)
_run_signed() {
  local attempt out
  for attempt in 1 2 3 4 5 6 7 8; do
    out="$(printf '%s\n' "$PW" | "$@" 2>&1 || true)"
    grep -q "resource temporarily unavailable" <<<"$out" || { printf '%s\n' "$out"; return 0; }
    echo "   (keybase DB busy - feeder is signing; retry $attempt in 3s)" >&2
    sleep 3
  done
  printf '%s\n' "$out"; return 1
}

echo "== oracle/v1 state =="
R="$(gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE1:" 2>&1)"
printf '%s\n' "$R" | grep -E "published median|GetPrice status|quorum:" 
if ! grep -qF "ANSWERING" <<<"$R"; then echo "NOT ANSWERING YET — aborting (retry after next cycle)"; exit 1; fi

echo ""
echo "== alice Deposit 500000000 (500 mock GNOT) into demo/v1 =="
simout="$(_run_signed gnokey maketx call -pkgpath "$DEMO1" -func Deposit -args 500000000 \
  -gas-fee 25000ugnot -gas-wanted 20000000 -simulate only \
  -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin alice)"
s="$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)"
[ -z "$s" ] && s="$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)"
if [ -z "$s" ]; then echo "SIM FAILED:"; printf '%s\n' "$simout" | tail -6; exit 1; fi
gw=$(( s + s / 10 )); fee="$(fee_for_gw "$gw")"
echo "   sim OK -> gw $gw fee ${fee}ugnot"
out="$(_run_signed gnokey maketx call -pkgpath "$DEMO1" -func Deposit -args 500000000 \
  -gas-fee "${fee}ugnot" -gas-wanted "$gw" \
  -chainid "$CHAINID" -remote "$RPC" -insecure-password-stdin alice)"
if grep -q "OK!" <<<"$out"; then grep -E "HEIGHT|TX HASH" <<<"$out" | sed 's/^/   /'; else
  echo "TX FAILED:"; printf '%s\n' "$out" | tail -10; exit 1; fi

echo ""
echo "== demo/v1 render (alice position open at the LIVE v1 median) =="
gnokey query "vm/qrender" -remote "$RPC" -data "$DEMO1:" 2>&1 | head -30
echo ""
echo "== run 3 log tail =="
tail -3 "/mnt/c/Users/USER/computing  logic/gfeed-runs/m5_onyx_run3.log"
echo "DEMO_V1_GOLIVE_DONE"
