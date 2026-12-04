#!/usr/bin/env bash
# Primary-source check v2: -send flag on maketx call, v1.8.0 layout.
set -u
cd "$HOME/gno-src" || exit 1
for f in gno.land/pkg/keyscli/maketx.go tm2/pkg/crypto/keys/client/maketx.go; do
  [ -f "$f" ] || continue
  echo "== $f =="
  grep -n '"send"' "$f" | head -5
done
echo "== callCmd flag registrations (search both trees) =="
grep -rn 'fs.StringVar(&cf.PkgPath\|"send"\|SendFlags\|cf.Send' gno.land/pkg/keyscli/maketx.go tm2/pkg/crypto/keys/client/maketx.go 2>/dev/null | head -20
echo "== gnokey call help (runtime surface) =="
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
gnokey maketx call --help 2>&1 | grep -E "^\s*-send|^\s*-gas|^\s*-func|^\s*-args|^\s*-simulate" | head -10
