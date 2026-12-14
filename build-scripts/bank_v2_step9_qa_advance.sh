#!/usr/bin/env bash
# Bank v2 Step 9: advance the QA gnodev chain past the oracle's 300-block
# staleness window with cheap self-sends, so the app's frozen-feed lane can be
# observed in the browser. gnodev -no-watch only produces blocks per tx.
set -uo pipefail
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="http://127.0.0.1:26657"; CHAINID="dev"; PW="dev-only-testnet"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE="gno.land/r/$NS/waag/oracle/v1"
strip_query() { awk 'NR==1{next} NR==2{sub(/^data: /,""); print; next} {print}'; }
qrender_h() { gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE:" 2>&1 | strip_query | awk '/chain height/ {print $3; exit}'; }

START=$(qrender_h); echo "start height: $START"
TARGET=$(( START + 315 ))
ok=0; fail=0; i=0
while :; do
  H=$(qrender_h)
  if [ -n "$H" ] && [ "$H" -ge "$TARGET" ]; then echo "reached height $H >= target $TARGET"; break; fi
  i=$((i+1))
  if [ "$i" -gt 400 ]; then echo "gave up after 400 txs at height $H"; break; fi
  out=$(printf '%s\n' "$PW" | gnokey maketx send -to "$NS" -send 1ugnot \
    -gas-wanted 2000000 -gas-fee 1000000ugnot -chainid $CHAINID -remote $RPC \
    -insecure-password-stdin alice 2>&1)
  if grep -q "OK!" <<<"$out"; then ok=$((ok+1)); else fail=$((fail+1)); [ "$fail" = 1 ] && tail -5 <<<"$out"; fi
  if [ $((i % 50)) = 0 ]; then echo "progress $i txs: ok=$ok fail=$fail height=$H"; fi
done
echo "final height: $(qrender_h) (ok=$ok fail=$fail)"
if [ "$ok" -gt 0 ]; then echo "OK! chain advanced past the 300-block staleness window without a new price"; else echo "advance FAILED: no tx landed"; fi
