#!/usr/bin/env bash
D="$HOME/gno-src/examples/gno.land/p/nt/avl/v0"
echo "=== tree.gno lines 1-90 (struct + core methods) ==="
sed -n '1,90p' "$D/tree.gno"
echo "=== real-world usage of avl.Tree across examples (top 15) ==="
grep -rn "avl.Tree\|avl.NewTree" "$HOME/gno-src/examples" --include="*.gno" | grep -v "/p/nt/avl/" | head -15
