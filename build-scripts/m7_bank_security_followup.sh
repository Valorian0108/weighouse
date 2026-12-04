#!/usr/bin/env bash
set -u
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RUNS="/mnt/c/Users/USER/computing  logic/gfeed-runs"
exec > >(tee -a "$RUNS/m7_bank_security_greps.log") 2>&1

echo; echo "=== follow-up probes 2: $(date '+%F %T %z') ==="
cd "$HOME/gno-src" || exit 1

echo "== A13c. grc20.Token: type decl + ALL methods (any receiver) =="
grep -n "type Token\|func (.*Token)" examples/gno.land/p/nt/grc20/v0/token.gno

echo; echo "== A18c. grc20reg realm answers on Onyx =="
gnokey query vm/qrender -data "gno.land/r/nt/grc20reg/v0:" -remote https://rpc.onyx.testnets.gno.land:443 2>&1 | head -6

echo FOLLOWUP2_DONE
