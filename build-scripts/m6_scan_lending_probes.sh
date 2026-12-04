#!/usr/bin/env bash
# M6 lending scan: authoritative on-chain probes (same method as the O21 tapster probe).
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
echo "date: $(date '+%F %T %z')"

echo "=== 1. ale_lend (tavern-finance) - tx-exports says submitted to onyx ==="
gnokey query "vm/qfile" -data "gno.land/r/g1wxpdsh7kt77eg4pm4wc2jx9lm5q5afnx6y053r/ale_lend" -remote "$RPC" 2>&1 | head -3
echo "--- qrender ale_lend (first 25 lines) ---"
gnokey query "vm/qrender" -data "gno.land/r/g1wxpdsh7kt77eg4pm4wc2jx9lm5q5afnx6y053r/ale_lend:" -remote "$RPC" 2>&1 | head -25

echo ""
echo "=== 2. clearcast/oracle - GPAS 'passed' 2026-11-30 04:39Z ==="
gnokey query "vm/qrender" -data "gno.land/r/g14ypwxsv5m6q72a4jsyw6zf3wd6fe4pj0r3l86t/clearcast/oracle:" -remote "$RPC" 2>&1 | head -20

echo ""
echo "=== 3. control: our own oracle/v1 must answer ==="
gnokey query "vm/qfile" -data "gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/oracle/v1" -remote "$RPC" 2>&1 | head -2

echo ""
echo "=== 4. tx-exports tree retry (branch main, lending filter) ==="
curl -sS -m 120 -H "Accept: application/vnd.github+json" \
  "https://api.github.com/repos/gnolang/tx-exports/git/trees/main?recursive=1" \
  | grep -oE '"path": "onyx.gno.land/extracted/[rp]/[^"]+"' \
  | grep -iE 'lend|borrow|liquidat|money|market|cdp|stable|collateral|loan|credit|volos|keel' \
  | sort -u | head -40
echo "(empty = no lending-named package submitted to onyx besides what section 1 covers)"
echo "LEND_SCAN_PROBES_DONE"
