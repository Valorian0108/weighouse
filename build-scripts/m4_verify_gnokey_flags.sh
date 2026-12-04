#!/usr/bin/env bash
# Verify gnokey maketx call flag surface in the v1.8.0 source (primary source check).
cd ~/gno-src || exit 1
echo "=== keyscli/maketx.go: CallFlags registration ==="
grep -n -A2 '"pkgpath"\|"func"\|"args"\|"gas-fee"\|"gas-wanted"\|"broadcast"\|"chainid"\|"remote"\|"simulate"' gno.land/pkg/keyscli/maketx.go | head -60
echo "=== where is CallFlags wired into gnokey cmd ==="
grep -rn "CallFlags" gno.land/cmd/gnokey/*.go tm2/pkg/crypto/keys/client/*.go 2>/dev/null | head -10
echo "=== insecure-password-stdin in maketx ==="
grep -rn "insecure-password-stdin\|insecurePasswordStdin\|ReadPassword" tm2/pkg/crypto/keys/client/maketx.go | head -10
