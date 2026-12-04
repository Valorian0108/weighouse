#!/usr/bin/env bash
echo "=== when is ReviveEnabled set true? ==="
grep -rn "ReviveEnabled" "$HOME/gno-src/gnovm/pkg/gnolang/"*.go | grep -v _test | head -12
echo "=== recover() used in example tests? ==="
grep -rn "recover()" "$HOME/gno-src/examples/gno.land/" --include="*_test.gno" | head -8
echo "=== recover in stdlibs/examples non-test gno code ==="
grep -rn "recover()" "$HOME/gno-src/examples/gno.land/" --include="*.gno" | grep -v _test | head -5
echo "=== grc20 test: does it SetRealm? ==="
grep -rn -B6 "func TestNewTokenValidation" "$HOME/gno-src/examples/gno.land/p/nt/grc20/v0/token_test.gno" | head -20
grep -rn "SetRealm\|NewUserRealm\|cross(" "$HOME/gno-src/examples/gno.land/p/nt/grc20/v0/token_test.gno" | head -8
