#!/usr/bin/env bash
# Bank v2 Step 8 security surface greps. Receipt for gfeed/docs/BANK_V2_SECURITY.md.
# Every claim in the review's surface tables must be reproducible from this log.
set -uo pipefail
BANK=/mnt/c/Users/USER/weighhouse-mainnet/gfeed/contracts/r/bank/v2
CDPM=/mnt/c/Users/USER/weighhouse-mainnet/gfeed/contracts/p/cdpmath/v0
RUNS=/mnt/c/Users/USER/weighhouse-mainnet/gfeed-runs
PROD="admin.gno bank.gno borrowing.gno feed.gno liquidate.gno render.gno saving.gno views.gno"

cd "$BANK" || exit 1
{
echo "=== bank v2 step 8 security surface greps: $(date '+%F %T %z') ==="
echo "production files: $PROD"

echo; echo "--- A1 exported functions ---"
grep -n '^func [A-Z]' $PROD

echo; echo "--- A2 exported package-level vars/consts (incl. block declarations) ---"
grep -n '^var [A-Z]\|^const [A-Z]' $PROD
awk '/^var \(|^const \(/{f=1;next} /^\)/{f=0} f&&/^[ \t]*[A-Z]/{print FILENAME": "$0}' $PROD

echo; echo "--- A3 requireUserCall sites (identity from the frame, never a parameter) ---"
grep -n 'requireUserCall(' $PROD

echo; echo "--- A4 assertAdmin sites ---"
grep -n 'assertAdmin(' $PROD

echo; echo "--- A5 refuseSentCoins coverage ---"
grep -n 'refuseSentCoins(' $PROD

echo; echo "--- A6 banker sites (want: exactly one, fresh per call) ---"
grep -n 'banker\.' $PROD

echo; echo "--- A7 unsafe sites (want: OriginSend only) ---"
grep -n 'unsafe\.' $PROD

echo; echo "--- A8 ledger sites (the WUSD mint/burn authority) ---"
grep -n 'ledger\.' $PROD

echo; echo "--- A9 recover/revive in production (want: none) ---"
grep -n 'recover()\|revive(' $PROD || echo "(none)"

echo; echo "--- A10 avl usage ---"
grep -n 'avl\.' $PROD

echo; echo "--- A11 cross( sites in production ---"
grep -n 'cross(' $PROD

echo; echo "--- A12 imports ---"
awk '/^import \(/,/^\)/' $PROD | grep -v '^import\|^)' | sort | uniq -c | sort -rn

echo; echo "--- A13 IsUserCall vs bare IsUser (want: no bare IsUser) ---"
grep -n 'IsUserCall()' $PROD
grep -n '\.IsUser()' $PROD || echo "(no bare IsUser)"

echo; echo "--- A14 realm-typed stored state (want: none) ---"
grep -n '^var [A-Za-z]* realm\b\|^var.* realm$' $PROD || echo "(none)"

echo; echo "--- A15 grc20 surface (Token export vs PrivateLedger) ---"
grep -n 'grc20\.\|PrivateLedger\|NewToken' $PROD

echo; echo "--- A16 risk gates on every price-dependent/pausable entry ---"
grep -n 'mustNotPaused(\|mustFeedAnswering(' $PROD

echo; echo "--- A17 pointer-returning exported funcs (want: none) ---"
grep -n '^func [A-Z].*) \*' $PROD || echo "(none)"

echo; echo "--- A18 time/rand/http on-chain (want: none) ---"
grep -n '"time"\|math/rand\|"net/http"' $PROD || echo "(none)"

echo; echo "--- A19 Iterate callbacks (want: only our own closures) ---"
grep -n 'Iterate(' $PROD

echo; echo "--- A20 price reads (every read must precede its writes) ---"
grep -n 'gnotPrice(\|GetPrice(' $PROD

echo; echo "--- A21 emit trail (every mutation event-logged) ---"
grep -n 'chain.Emit(' $PROD

echo; echo "--- A22 test inventory ---"
grep -c '^func Test' *_test.gno
echo "total test functions: $(grep -h '^func Test' *_test.gno | wc -l)"

cd "$CDPM" || exit 1
echo; echo "--- A23 cdpmath exported surface ---"
grep -n '^func [A-Z]' cdpmath.gno

echo; echo "--- A24 cdpmath imports (want: pure, no chain access) ---"
awk '/^import \(/,/^\)/' cdpmath.gno || grep -n '^import' cdpmath.gno || echo "(no imports)"

echo; echo "--- A25 cdpmath state/callbacks (want: none) ---"
grep -n '^var \|func(' cdpmath.gno | grep -v '^\s*//' || echo "(no package vars or function params)"

echo; echo "=== GREPS_DONE ==="
} 2>&1 | tee "$RUNS/bank_v2_step8_security_greps.log"
