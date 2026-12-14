#!/usr/bin/env bash
# Bank v2 Step 10: run the v2 flows against the LIVE Onyx bank, one phase per
# invocation. Every call is simulated first; the simulate text carries the
# refusal proof for refused flows, and only flows expected to succeed are then
# broadcast (except the frozen/pause refusal proofs, which broadcast on purpose
# so the chain's own receipt carries the contract's words, same method as the
# M8.4 refusal mirrors).
#
#   phases: frozen   mint/remove/liquidate refuse while the feed is stale,
#                    savings refuse on balance not on freeze (feed stays untouched)
#           pause    owner pause flips mint to the paused refusal, unpause restores
#           heal     both feeders step the median up in 9 percent steps toward a
#                    target (default 45000) inside the deviation guard
#           mint     bob mints the 1 WUSD minimum against 50 GNOT (NEEDS heal first)
#           save     bob deposits his 1 WUSD, withdraws half the shares
#           exits    repay part, add collateral (rerun: addgnot), remove part,
#                    withdraw part
#           crash    step the median down inside the 10 percent guard until it is
#                    under 10000 micro: bob turns liquidatable AND RepayWithGNOT's
#                    1 GNOT minimum fits under the tiny reserve (moves the shared
#                    Onyx feed; heal restores it)
#           repaygnot bob repays with 1 attached GNOT at the crashed price
#           liquidate bob self-liquidates a slice (Liquidate burns the CALLER's
#                    WUSD and alice holds none; self-liquidation is legal)
#           heal     steps the median back up to the target; leaves bob green
#
# TESTNET KEYS ONLY. Onyx fee discipline: fee = gas-wanted * 125 / 100000 ugnot
# (chain minimum price 1ugnot/1000gas times a 1.25 margin), charged in full.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
PHASE="${1:?usage: bank_v2_step10_onyx_flows.sh <phase>}"
RPC="https://rpc.onyx.testnets.gno.land:443"; CHAINID="onyx-1"
PW="${GNOKEY_PW:-dev-only-testnet}"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
BANK="gno.land/r/$NS/waag/bank/v2"
BOB=$(gnokey list 2>/dev/null | awk -v k="demo-bob" '$2==k {for(i=1;i<=NF;i++) if($i=="addr:") print $(i+1)}' | head -1)
GW=20000000; FEE=25000ugnot
FAILS=0
echo "=== bank v2 step 10 flows, phase $PHASE: $(date '+%F %T %z') ==="
echo "bob=$BOB"
[ -n "$BOB" ] || { echo "FATAL: demo-bob key missing"; exit 1; }

sim_call() { # signer pkg func [send] args...  -> prints simulate output, returns it in $SIMOUT
  local signer="$1" pkg="$2" func="$3" send="$4"; shift 4
  local argstr=""; local a
  for a in "$@"; do argstr="$argstr -args $a"; done
  local sendflag=""
  [ -n "$send" ] && sendflag="-send $send"
  SIMOUT="$(printf '%s\n' "$PW" | gnokey maketx call -pkgpath "$pkg" -func "$func" $sendflag $argstr \
      -gas-wanted $GW -gas-fee $FEE -simulate only \
      -chainid $CHAINID -remote "$RPC" -insecure-password-stdin "$signer" 2>&1 || true)"
}
bc_call() { # same args, broadcast for real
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
expect_refusal() { # word signer pkg func [send] args...
  local word="$1"; shift
  local label="$2 $4"
  sim_call "$@"
  if grep -qi "$word" <<<"$SIMOUT"; then
    echo "  [sim refusal ok] $label: $(grep -i "$word" <<<"$SIMOUT" | head -1 | tr -s ' ')"
  else
    echo "  [FAIL] $label: expected refusal containing '$word'"; tail -6 <<<"$SIMOUT"; FAILS=$((FAILS+1))
  fi
}
median_now() {
  # render line: "published median: $0.039012  (39012 raw)" -> print raw micro
  gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 \
    | awk '/published median/ {gsub(/[()]/,"",$4); print $4; exit}'
}
feed_status() {
  gnokey query vm/qrender -remote "$RPC" -data "$ORACLE:" 2>&1 \
    | awk '/GetPrice status/ {$1=""; $2=""; print; exit}' | tr -s ' '
}

case "$PHASE" in
  frozen)
    echo "feed status: $(feed_status)"
    # Mint gate order is paused -> amount floor -> feed, so the frozen proof
    # must use a legal 1 WUSD amount to actually reach the freeze gate.
    expect_refusal frozen demo-bob "$BANK" Mint 1000000ugnot 1000000
    bc_call  demo-bob "$BANK" Mint 1000000ugnot 1000000
    grep -q "OK!" <<<"$BOUT" && { echo "  [FAIL] frozen mint broadcast succeeded"; FAILS=$((FAILS+1)); }
    expect_refusal frozen alice "$BANK" Liquidate "" "$BOB" 1
    # RemoveCollateral checks the position before the feed, so with no position
    # yet its honest refusal is the collateral one; the frozen proof for removal
    # rides on Mint and Liquidate here, whose feed gates come first.
    expect_refusal "no collateral to remove" demo-bob "$BANK" RemoveCollateral "" 1
    # savings stay open while frozen: the refusal must be the balance, not the feed
    expect_refusal balance demo-bob "$BANK" DepositWUSD "" 1000000
    ;;
  pause)
    bc_call alice "$BANK" Pause "" true
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] pause broadcast"; FAILS=$((FAILS+1)); }
    expect_refusal paused demo-bob "$BANK" Mint 1000000ugnot 1000000
    bc_call alice "$BANK" Pause "" false
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] unpause broadcast"; FAILS=$((FAILS+1)); }
    expect_refusal frozen demo-bob "$BANK" Mint 1000000ugnot 1000000
    ;;
  heal)
    # Step the median up in 9 percent steps: the oracle's deviation guard
    # rejects any submission more than 10 percent off the published median.
    TARGET="${2:-45000}"
    P=$(median_now); echo "start median $P; stepping up 9 percent toward $TARGET"
    for i in $(seq 1 24); do
      [ -n "$P" ] || { echo "  [FAIL] no median to climb from"; FAILS=$((FAILS+1)); break; }
      [ "$P" -ge "$TARGET" ] && { echo "  median $P is at or above target"; break; }
      P=$(( P * 109 / 100 )); [ "$P" -gt "$TARGET" ] && P="$TARGET"
      bc_call feeder-kucoin "$ORACLE" SubmitPrice "" kucoin GNOT "$P"
      bc_call feeder-kraken "$ORACLE" SubmitPrice "" kraken GNOT "$P"
      M=$(median_now); echo "  step $i: submitted $P, median now $M"; P="$M"
    done
    echo "feed status: $(feed_status), median $(median_now)"
    [ "$(median_now)" -ge "$TARGET" ] || { echo "  [FAIL] heal did not reach target"; FAILS=$((FAILS+1)); }
    ;;
  mint)
    echo "feed status: $(feed_status), median $(median_now)"
    # 50 GNOT at 45000 micro prices to 2.25 USD; 1 WUSD mint books 1.01 debt,
    # so the ratio opens at 222 percent, above the 200 percent floor.
    sim_call demo-bob "$BANK" Mint 50000000ugnot 1000000
    if grep -qiE "refused|panic" <<<"$SIMOUT"; then
      echo "  [FAIL] mint still refuses: $(grep -iE 'refused|panic' <<<"$SIMOUT" | head -2)"; FAILS=$((FAILS+1)); exit 1
    fi
    bc_call demo-bob "$BANK" Mint 50000000ugnot 1000000
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] mint broadcast"; FAILS=$((FAILS+1)); }
    ;;
  save)
    # Deposit the whole 1 WUSD (the floor), then take back half the shares so
    # bob keeps WUSD for the repay flows. First deposit is 1:1 (empty pool).
    bc_call demo-bob "$BANK" DepositWUSD "" 1000000
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] deposit broadcast"; FAILS=$((FAILS+1)); }
    bc_call demo-bob "$BANK" WithdrawWUSD "" 500000
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] withdraw broadcast"; FAILS=$((FAILS+1)); }
    ;;
  exits)
    bc_call demo-bob "$BANK" Repay "" 400000
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] repay broadcast"; FAILS=$((FAILS+1)); }
    bc_call demo-bob "$BANK" AddCollateral 500000ugnot
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] add broadcast"; FAILS=$((FAILS+1)); }
    bc_call demo-bob "$BANK" RemoveCollateral "" 100000
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] remove broadcast"; FAILS=$((FAILS+1)); }
    bc_call demo-bob "$BANK" WithdrawWUSD "" 100000
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] withdraw broadcast"; FAILS=$((FAILS+1)); }
    ;;
  repaygnot)
    # RepayWithGNOT values the ATTACHED GNOT through CollateralValueMicroUSD,
    # whose floor demands >= 1 GNOT, and burns matching WUSD from the RESERVE
    # (0.01 WUSD here, from the mint fee). So this runs only after `crash` put
    # the median under 10000 micro: 1 GNOT then prices to <= the reserve.
    bc_call demo-bob "$BANK" RepayWithGNOT 1000000ugnot
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] repaygnot broadcast"; FAILS=$((FAILS+1)); }
    ;;
  addgnot)
    # rerun of the AddCollateral broadcast the exits phase fumbled on the
    # empty-arg bug; send-only entry, no args.
    bc_call demo-bob "$BANK" AddCollateral 500000ugnot
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] add broadcast"; FAILS=$((FAILS+1)); }
    ;;
  crash)
    # Step the median down in 9 percent steps (inside the oracle's deviation
    # guard) until it is under 10000 micro. That is deep enough to make bob's
    # ~50 GNOT / ~0.6 WUSD position liquidatable (line ~19300 micro) AND small
    # enough that RepayWithGNOT's 1 GNOT minimum prices under the 0.01 WUSD
    # reserve, so both flows can run against the crashed feed.
    P=$(median_now); echo "start median $P; stepping down 9 percent inside the guard"
    for i in $(seq 1 20); do
      P=$(( P * 91 / 100 )); [ "$P" -lt 100 ] && break
      bc_call feeder-kucoin "$ORACLE" SubmitPrice "" kucoin GNOT "$P"
      bc_call feeder-kraken "$ORACLE" SubmitPrice "" kraken GNOT "$P"
      M=$(median_now); echo "  step $i: submitted $P, median now $M"
      if [ -n "$M" ] && [ "$M" -lt 10000 ]; then echo "  median under the reserve line"; break; fi
    done
    ;;
  liquidate)
    # Liquidate burns WUSD from the CALLER, and alice holds none; bob still
    # holds ~0.2 WUSD, so bob self-liquidates (the contract allows it).
    REPAY="${2:-100000}"
    echo "liquidating $REPAY micro-WUSD of bob's debt (bob as liquidator)"
    bc_call demo-bob "$BANK" Liquidate "" "$BOB" "$REPAY"
    grep -q "OK!" <<<"$BOUT" || { echo "  [FAIL] liquidate broadcast"; FAILS=$((FAILS+1)); }
    ;;
  *) echo "unknown phase: $PHASE"; exit 2 ;;
esac

echo; echo "=== bank v2 render after phase $PHASE ==="
gnokey query vm/qrender -remote "$RPC" -data "$BANK:" 2>&1 | sed -n '2,24p'
if [ "$FAILS" = 0 ]; then echo "OK! phase $PHASE done"; else echo "$FAILS checks failed"; fi
echo STEP10_FLOWS_DONE
