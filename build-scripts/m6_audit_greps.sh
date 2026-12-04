#!/usr/bin/env bash
# M6 audit greps: exported surface + red-flag patterns across v1 + feedmath.
set -u
cd "/mnt/c/Users/USER/computing  logic/gfeed/contracts"
FILES="r/oracle/v1 r/demo/v1 p/feedmath/v0"
echo "== exported package vars (must be none) =="
grep -n '^var [A-Z]' $FILES/*.gno | grep -v _test || echo "none"
echo "== exported types =="
grep -n '^type [A-Z]' $FILES/*.gno | grep -v _test || echo "none"
echo "== feedmath exported funcs (guards.gno) =="
grep -n '^func [A-Z]' p/feedmath/v0/guards.gno
echo "== OriginSend / banker / coin handling (must be none) =="
grep -rn 'OriginSend\|GetBanker\|SendCoins' r/oracle/v1 r/demo/v1 p/feedmath/v0 | grep -v _test || echo "none"
echo "== test20 import (must be none) =="
grep -rn 'tests/vm/test20' $FILES || echo "none"
echo "== unsafe imports (must be none) =="
grep -rn 'chain/runtime/unsafe' $FILES | grep -v _test || echo "none"
echo "== non-stdlib, non-project imports (full dependency list) =="
grep -rh '"' $FILES/*.gno | grep -v _test | grep -oE '"[a-z][^"]*"' | sort -u
echo "== exported funcs returning pointer types (must be none) =="
grep -n '^func [A-Z].*\*' $FILES/*.gno | grep -v _test || echo "none"
echo "== realm-typed vars/fields (must be none) =="
grep -nE '(var|^\t)[a-zA-Z]+ +realm\b' $FILES/*.gno | grep -v _test || echo "none"
echo "== recover() usages =="
grep -rn 'recover()' $FILES | grep -v _test || echo "none"
echo "M6_AUDIT_GREPS_DONE"
