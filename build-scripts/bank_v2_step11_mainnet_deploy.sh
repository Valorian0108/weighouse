#!/usr/bin/env bash
# Bank v2 Step 11: deploy cdpmath and bank/v2 to MAINNET (gnoland-1).
#
#   bash bank_v2_step11_mainnet_deploy.sh simulate   dry runs only, never broadcasts, costs nothing
#   bash bank_v2_step11_mainnet_deploy.sh deploy      simulate first, then broadcast (SPENDS REAL GNOT)
#
# Discipline copied from bank_v2_step10_onyx_deploy.sh and gfeed/scripts/deploy.sh
# (ledger O16/O22/O65): every addpkg is simulated before it is broadcast; a
# simulate that shows an RPC failure and no usable result aborts the run instead
# of broadcasting. Mainnet gas price is 1 ugnot per 1000 gas (MAINNET_PLAN §0) and
# storage is 100 ugnot per byte, charged IN ADDITION to gas. The gas-fee cap is
# gw * 125 / 100000 ugnot (1.25x the chain minimum), the same formula Onyx used.
# REAL MAINNET KEY: signer alice controls g14xvxs5...nlh and its ~39 GNOT. The
# password comes from the environment and never enters argv.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="${GNOROOT:-$HOME/gno-src}"
MODE="${1:?usage: bank_v2_step11_mainnet_deploy.sh <simulate|deploy>}"
RPC="https://rpc.gno.land:443"; CHAINID="gnoland-1"
PW="${GNOKEY_PW:-dev-only-testnet}"; SIGNER="alice"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
CDPMATH="gno.land/p/$NS/waag/cdpmath/v0"
BANK="gno.land/r/$NS/waag/bank/v2"
REPO="/mnt/c/Users/USER/weighhouse-mainnet/gfeed"
GAS_MARGIN_PCT=10
fee_for_gw() { echo $(( $1 * 125 / 100000 )); }
FAILS=0

echo "=== bank v2 step 11 MAINNET deploy ($MODE): $(date '+%F %T %z') ==="
echo "rpc=$RPC chainid=$CHAINID signer=$SIGNER"
if [ "$MODE" = "deploy" ]; then echo "!! DEPLOY MODE: this broadcasts to gnoland-1 and spends REAL GNOT !!"; fi

balance() { gnokey query "bank/balances/$NS" -remote "$RPC" 2>&1 | grep -E '^data:' | head -1; }
echo "alice before: $(balance)"

deploy_one() { # pkgpath pkgdir fallback-gw
  local pp="$1" pd="$2" fb="$3" simout suggested gw gasfee
  echo; echo "-- [1/2] simulate: $pp"
  simout="$(printf '%s\n' "$PW" | gnokey maketx addpkg \
      -pkgpath "$pp" -pkgdir "$pd" \
      -gas-fee "$(fee_for_gw "$fb")ugnot" -gas-wanted "$fb" \
      -simulate only -chainid "$CHAINID" -remote "$RPC" \
      -insecure-password-stdin "$SIGNER" 2>&1 || true)"
  if grep -q "already exists" <<<"$simout"; then
    echo "-- SKIP (already on chain): $pp"; return 0
  fi
  if grep -qE "unable to call RPC method|connection reset|i/o timeout|EOF" <<<"$simout" \
     && ! grep -qE "GAS USED|already exists" <<<"$simout"; then
    echo "-- FATAL: RPC/network failure during simulate of $pp."
    echo "-- Refusing to broadcast. Re-run when the RPC is healthy (idempotent)."
    exit 3
  fi
  suggested="$(grep -oE 'suggested gas-wanted \(gas used \+ 5%\): [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)"
  [ -z "$suggested" ] && suggested="$(grep -oE 'suggested, with 5% margin: [0-9]+' <<<"$simout" | grep -oE '[0-9]+$' || true)"
  gw="${suggested:-$fb}"
  case "$gw" in (''|*[!0-9]*) gw="$fb" ;; esac
  [ "$gw" -lt 1000000 ] && gw="$fb"
  gw=$(( gw + gw * GAS_MARGIN_PCT / 100 ))
  gasfee="$(fee_for_gw "$gw")ugnot"
  { grep -E "GAS USED|GAS WANTED|STORAGE (DELTA|FEE)|TOTAL TX COST|Error" <<<"$simout" || echo "(no estimate lines)"; } | sed 's/^/   sim: /'
  echo "-- gas-wanted $gw, mainnet gas-fee cap $gasfee"
  if [ "$MODE" = "simulate" ]; then echo "-- dry-run only, not broadcast"; return 0; fi
  echo "-- [2/2] DEPLOY (BROADCAST): $pp"
  local out
  out="$(printf '%s\n' "$PW" | gnokey maketx addpkg \
      -pkgpath "$pp" -pkgdir "$pd" \
      -gas-fee "$gasfee" -gas-wanted "$gw" \
      -chainid "$CHAINID" -remote "$RPC" \
      -insecure-password-stdin "$SIGNER" 2>&1)"
  printf '%s\n' "$out" | grep -E "OK!|TX HASH|HEIGHT|STORAGE|Error|Data:" | head -8 | sed 's/^/   tx: /'
  if ! grep -q "OK!" <<<"$out"; then
    echo "FATAL: deploy failed: $pp"; tail -14 <<<"$out"; exit 1
  fi
  sleep 3
}

deploy_one "$CDPMATH" "$REPO/contracts/p/cdpmath/v0" 90000000
deploy_one "$BANK"    "$REPO/contracts/r/bank/v2"   400000000

if [ "$MODE" = "simulate" ]; then
  echo; echo "OK! step 11 simulate pass complete: no broadcast, no GNOT spent. Review STORAGE FEE + TOTAL TX COST above."
  echo STEP11_SIMULATE_DONE; exit 0
fi

echo; echo "=== verify: cdpmath answers, bank v2 renders and is OPEN ==="
strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
FEE=$(gnokey query vm/qeval -remote "$RPC" -data "$CDPMATH.MintingFeeMicroWUSD(1000000)" 2>&1 | strip_query | head -1)
echo "cdpmath MintingFeeMicroWUSD(1000000) = $FEE (expect (10000 int64))"
[ "$FEE" = "(10000 int64)" ] || { echo "FAIL: cdpmath fee wrong"; FAILS=$((FAILS+1)); }
HF=$(gnokey query vm/qeval -remote "$RPC" -data "$CDPMATH.HealthFactor100(2000000, 45000, 45000)" 2>&1 | strip_query | head -1)
echo "cdpmath HealthFactor100(2 GNOT, 45000, 45000) = $HF (expect (125 int64))"
[ "$HF" = "(125 int64)" ] || { echo "FAIL: cdpmath hf wrong"; FAILS=$((FAILS+1)); }
R=$(gnokey query vm/qrender -remote "$RPC" -data "$BANK:" 2>&1 | strip_query)
printf '%s\n' "$R" | head -16
printf '%s\n' "$R" | grep -q "status:       OPEN" || { echo "FAIL: bank v2 not OPEN"; FAILS=$((FAILS+1)); }
printf '%s\n' "$R" | grep -q "total debt:        0.000000 WUSD" || { echo "FAIL: bank v2 debt not zero"; FAILS=$((FAILS+1)); }
PAUSED=$(gnokey query vm/qeval -remote "$RPC" -data "$BANK.Paused()" 2>&1 | strip_query | head -1)
ADMIN=$(gnokey query vm/qeval -remote "$RPC" -data "$BANK.Admin()" 2>&1 | strip_query | head -1)
echo "Paused() = $PAUSED (expect (false bool))"; echo "Admin() = $ADMIN"
[ "$PAUSED" = "(false bool)" ] || { echo "FAIL: bank born paused"; FAILS=$((FAILS+1)); }
[ "$ADMIN" = "(\"$NS\" .uverse.address)" ] || { echo "FAIL: admin is not the deployer"; FAILS=$((FAILS+1)); }
echo "alice after: $(balance)"
if [ "$FAILS" = 0 ]; then
  echo "OK! bank v2 is live on MAINNET: cdpmath and bank/v2 deployed, empty bank OPEN, pause key is the deployer"
else
  echo "$FAILS verification checks failed"
fi
echo STEP11_DEPLOY_DONE
