#!/usr/bin/env bash
# M7.4 SECURITY pass: surface greps + primary-source checks for the bank realm.
# Receipt per §13: everything tees to gfeed-runs/.
set -u
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
BANK="/mnt/c/Users/USER/computing  logic/gfeed/contracts/r/bank/v1"
SRC="$HOME/gno-src"
exec > >(tee "$RUNS/m7_bank_security_greps.log") 2>&1

echo "=== M7.4 bank security greps: $(date '+%F %T %z') ==="

cd "$BANK" || exit 1
PROD="bank.gno feed.gno saving.gno borrowing.gno render.gno"

echo; echo "== A1. every exported function signature (production files) =="
grep -n "^func [A-Z]" $PROD

echo; echo "== A2. exported vars =="
grep -n "^var\|^	Token" $PROD | head -20

echo; echo "== A3. any exported function returning a pointer or tree =="
grep -nE "^func [A-Z][^)]*\) ?(\*|avl\.Tree)" $PROD || echo "(none)"

echo; echo "== A4. banker usage (must be fresh-per-call, RealmSend only) =="
grep -n "banker\." $PROD

echo; echo "== A5. unsafe usage (OriginSend only) =="
grep -n "unsafe\." $PROD

echo; echo "== A6. IsUserCall guards (count per file) vs bare IsUser() =="
grep -c "IsUserCall()" $PROD
echo "-- bare IsUser() occurrences (must be 0 outside comments):"
grep -n "IsUser()" $PROD | grep -v IsUserCall || echo "(none)"

echo; echo "== A7. recover()/revive( in production files (comments only allowed) =="
grep -n "recover()\|revive(" $PROD || echo "(none)"

echo; echo "== A8. realm-typed stored state (must be none; address only) =="
grep -nE "^\s+(var\s+)?\w+\s+realm\b" $PROD || echo "(none)"
grep -n "poolAddr address" bank.gno

echo; echo "== A9. all imports across production files =="
for f in $PROD; do echo "--- $f"; sed -n '/^import (/,/^)/p' "$f"; done

echo; echo "== A10. cross(cur) / NewBanker / NewToken: everywhere cur leaves the realm =="
grep -n "cross(cur)\|NewBanker\|NewToken" $PROD

echo; echo "== A11. Iterate callbacks (all must be our own closures) =="
grep -n "Iterate(" $PROD

echo; echo "== A12. ledger (mint authority) touch points =="
grep -n "ledger\." $PROD

echo; echo "== A13. grc20.Token exported method surface (v1.8.0 primary source) =="
cd "$SRC" || exit 1
grep -n "^func (t \*Token)\|^func (x \*Token)\|^func (.*\*Token)" examples/gno.land/p/nt/grc20/v0/token.gno | head -30

echo; echo "== A14. grc20 Token struct fields (exported fields would alias state) =="
sed -n '/^type Token struct/,/^}/p' examples/gno.land/p/nt/grc20/v0/token.gno

echo; echo "== A15. PrivateLedger surface (who can Mint/Burn) =="
grep -n "^func (x \*PrivateLedger)\|^func (.*PrivateLedger)" examples/gno.land/p/nt/grc20/v0/token.gno | head -10

echo; echo "== A16. OriginSend semantics (v1.8.0 stdlib source) =="
grep -rn "func OriginSend" gnovm/stdlibs/ | head -5
f=$(grep -rln "func OriginSend" gnovm/stdlibs/ | head -1)
[ -n "$f" ] && sed -n "/func OriginSend/,/^}/p" "$f"

echo; echo "== A17. banker SECURITY note (persistence rule primary text) =="
grep -rn -A6 "SECURITY" gnovm/stdlibs/banker/banker.gno | head -30

echo; echo "== A18. Onyx prerequisite: grc20reg realm answers =="
gnokey query "vm/qrender" -data "gno.land/r/nt/grc20reg/v0:" -remote https://rpc.onyx.testnets.gno.land:443 2>&1 | head -8

echo; echo "== A19. Onyx prerequisite: ale_lend (live) imports prove nt/avl + nt/grc20 deployed =="
grep -n "gno.land/p/nt\|gno.land/r/nt" "$RUNS/m6_ale_lend_source.gno.txt" | head -10

echo; echo "== A20. bank test files: banker-never-stored + rounding + custody tests present =="
cd "$BANK" || exit 1
grep -ln "TestBankerNeverStored" *_test.gno
grep -ln "TestRoundingAttackIsDead" *_test.gno
grep -ln "Reconcil\|reconcile" *_test.gno

echo SECURITY_GREPS_DONE
