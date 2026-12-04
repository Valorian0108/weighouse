#!/usr/bin/env bash
echo "=== emit_event.gno (full) ==="
cat "$HOME/gno-src/gnovm/stdlibs/chain/emit_event.gno"
echo "=== grc20reg usage + import ==="
sed -n '1,20p' "$HOME/gno-src/examples/gno.land/r/nt/grc20reg/v0/grc20reg.gno"
sed -n '45,60p' "$HOME/gno-src/examples/gno.land/r/nt/grc20reg/v0/grc20reg.gno"
echo "=== users/store.go event const convention ==="
grep -rn "RegisterUserEvent\s*=" "$HOME/gno-src/examples/gno.land/r/sys/users/"*.gno | head -3
