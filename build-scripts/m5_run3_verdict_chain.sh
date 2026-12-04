#!/usr/bin/env bash
# RUN 3 verdict: final chain state + balance reconciliation (feeder stopped).
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
NS="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
ORACLE1="gno.land/r/$NS/waag/oracle/v1"
DEMO1="gno.land/r/$NS/waag/demo/v1"

echo "== oracle/v1 final render =="
gnokey query "vm/qrender" -remote "$RPC" -data "$ORACLE1:" 2>&1 | head -20
echo ""
echo "== demo/v1 final render =="
gnokey query "vm/qrender" -remote "$RPC" -data "$DEMO1:" 2>&1 | sed -n '1,30p'
echo ""
echo "== balances =="
for k in g1dg7cgrdevgt80c7m5x3vy6k2dywts9hkrptpw0 g1lhmlntfyxgtax4hwrtwtts80qga5h3m0e892kh g1kenddl5kj9x67vu65gp2zx6yfyy9fqgq7nutcw "g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"; do
  printf '%s -> ' "$k"
  gnokey query "bank/balances/$k" -remote "$RPC" 2>&1 | grep -E "data:" || true
done
echo ""
echo "== reconciliation math (submissions x 11,375) =="
python3 - <<'EOF'
# per log: 46 cycles. kucoin missed cycle 9 (FETCH-ERR) -> 45 subs.
# kraken+coingecko missed cycle 3 (SUBMIT-ERR) and cycle 9 -> 44 subs each.
FEE = 11375
start = {"kucoin": 98066305, "kraken": 17518750, "coingecko": 17576235}
subs  = {"kucoin": 45, "kraken": 44, "coingecko": 44}
for k in start:
    print(f"{k}: {start[k]} - {subs[k]}x{FEE} = {start[k] - subs[k]*FEE}")
# alice: start 37551767, then Deposit during run: gas fee 14603 + storage (position bytes x 100)
print("alice expected: 37551767 - 14603 - storage_bytes*100 (v0 flow stored 2126 B -> 212600)")
print("alice expected if storage same as v0:", 37551767 - 14603 - 212600)
EOF
echo "RUN3_VERDICT_CHAIN_DONE"
