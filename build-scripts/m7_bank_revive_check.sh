#!/usr/bin/env bash
# Primary-source check (discipline #1): exact semantics of revive() in gno
# v1.8.0 on disk, and real usage examples of catching a CROSS-REALM panic.
set -u
cd "$HOME/gno-src" || exit 1

echo "== 1. revive as a builtin: where is it defined =="
grep -rn '"revive"' --include="*.go" gnovm/ | head -10

echo
echo "== 2. revive implementation/semantics =="
grep -rn -B2 -A12 "func.*[Rr]evive" gnovm/pkg/gnolang/machine.go 2>/dev/null | head -60

echo
echo "== 3. docs/comments mentioning revive =="
grep -rn -i "revive" --include="*.go" gnovm/pkg/gnolang/op_*.go gnovm/pkg/gnolang/func.go 2>/dev/null | head -15

echo
echo "== 4. example usage in the examples tree (cross-realm catch) =="
grep -rln "revive()" examples/ 2>/dev/null | head -8

echo
echo "== 5. the canonical example, if found =="
f=$(grep -rln "revive()" examples/ 2>/dev/null | head -1)
if [ -n "$f" ]; then echo "--- $f ---"; grep -n -B6 -A14 "revive()" "$f" | head -60; else echo "(none found)"; fi

echo
echo "== 6. does recover() alone catch cross-realm panics? look for tests =="
grep -rln "revive" gnovm/tests/ 2>/dev/null | head -10
echo PRIMARY_CHECK_DONE
