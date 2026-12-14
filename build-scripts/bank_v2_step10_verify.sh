#!/usr/bin/env bash
# Bank v2 Step 10: READ-ONLY verification that cdpmath and bank/v2 are live on
# Onyx and answer exactly as the tests say. Rerunnable at any time; the deploy
# script calls the same checks inline, this file exists so the proof can be
# repeated independently (and after any RPC lag settles).
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
CDPMATH="gno.land/p/$NS/waag/cdpmath/v0"
BANK="gno.land/r/$NS/waag/bank/v2"
FAILS=0
strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
qeval() { gnokey query vm/qeval -remote "$RPC" -data "$1" 2>&1 | strip_query | head -1; }

echo "=== bank v2 step 10 verify: $(date '+%F %T %z') ==="
curl -s -m 15 "$RPC/status" | grep -E '"latest_block_height"' | tr -d ' '

FEE=$(qeval "$CDPMATH.MintingFeeMicroWUSD(1000000)")
echo "cdpmath MintingFeeMicroWUSD(1000000) = $FEE (expect (10000 int64))"
[ "$FEE" = "(10000 int64)" ] || FAILS=$((FAILS+1))
# HF100 scales 160 percent to 100 (the liquidation point), so a 200 percent
# position reads 125; that is the same scale the app's green zone starts at.
HF=$(qeval "$CDPMATH.HealthFactor100(2000000, 45000, 45000)")
echo "cdpmath HealthFactor100(2000000, 45000, 45000) = $HF (expect (125 int64))"
[ "$HF" = "(125 int64)" ] || FAILS=$((FAILS+1))
LIQ=$(qeval "$CDPMATH.IsLiquidatable(1000000, 45000, 30000000)")
echo "cdpmath IsLiquidatable(1 GNOT, 45000, 30 WUSD) = $LIQ (expect (true bool))"
[ "$LIQ" = "(true bool)" ] || FAILS=$((FAILS+1))

R=$(gnokey query vm/qrender -remote "$RPC" -data "$BANK:" 2>&1 | strip_query)
printf '%s\n' "$R" | head -16
printf '%s\n' "$R" | grep -q "status:       OPEN" || { echo "FAIL: bank v2 not OPEN"; FAILS=$((FAILS+1)); }
printf '%s\n' "$R" | grep -q "total debt:        0.000000 WUSD" || { echo "FAIL: debt not zero"; FAILS=$((FAILS+1)); }
PAUSED=$(qeval "$BANK.Paused()")
ADMIN=$(qeval "$BANK.Admin()")
POOL=$(qeval "$BANK.PoolWusd()")
SHARES=$(qeval "$BANK.TotalShares()")
echo "Paused() = $PAUSED (expect (false bool)) | Admin() = $ADMIN"
echo "PoolWusd() = $POOL (expect (0 int64)) | TotalShares() = $SHARES (expect (0 int64))"
[ "$PAUSED" = "(false bool)" ] || FAILS=$((FAILS+1))
[ "$ADMIN" = "(\"$NS\" .uverse.address)" ] || FAILS=$((FAILS+1))
[ "$POOL" = "(0 int64)" ] || FAILS=$((FAILS+1))
[ "$SHARES" = "(0 int64)" ] || FAILS=$((FAILS+1))
if [ "$FAILS" = 0 ]; then
  echo "OK! bank v2 verified live on Onyx: math answers, empty bank OPEN, pause key is the deployer"
else
  echo "$FAILS verification checks failed"
fi
echo STEP10_VERIFY_DONE
