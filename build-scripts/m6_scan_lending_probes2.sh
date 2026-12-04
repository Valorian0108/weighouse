#!/usr/bin/env bash
# M6 lending scan part 2: keelrate live?, volos on onyx?, clearcast feed internals. Saves receipts.
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="https://rpc.onyx.testnets.gno.land:443"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
LOG="$RUNS/m6_lending_scan_probes2.log"
{
echo "date: $(date '+%F %T %z')"
echo "=== keelrate (Mofofk/keel p/ pkg, in tx-exports) - live on onyx? ==="
gnokey query "vm/qfile" -data "gno.land/p/g1gmllmzz8kx2m75f0t2ylmc5gcfpcl4yaf9nhgm/keelrate" -remote "$RPC" 2>&1 | head -3
echo "=== volos (gnoverse, dormant repo) - ever submitted to onyx? (expect NOT FOUND) ==="
gnokey query "vm/qfile" -data "gno.land/r/gnovse/volos" -remote "$RPC" 2>&1 | head -3
echo "=== clearcast/feed package (the math behind clearcast oracle) ==="
gnokey query "vm/qfile" -data "gno.land/p/g14ypwxsv5m6q72a4jsyw6zf3wd6fe4pj0r3l86t/clearcast/feed" -remote "$RPC" 2>&1 | head -5
echo "=== clearcast oracle full file list ==="
gnokey query "vm/qfile" -data "gno.land/r/g14ypwxsv5m6q72a4jsyw6zf3wd6fe4pj0r3l86t/clearcast/oracle" -remote "$RPC" 2>&1 | head -8
} 2>&1 | tee "$LOG"
echo "PROBES2_DONE"
