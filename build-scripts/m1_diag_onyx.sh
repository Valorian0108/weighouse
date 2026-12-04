#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
PKGP="gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/m1/counter/v0"
RPC="https://rpc.onyx.testnets.gno.land:443"
echo "=== now UTC ==="
date -u +%H:%M:%SZ
echo "=== verdict row ==="
curl -sL --max-time 20 "https://gpas.onyx.testnets.gno.land/?path=$PKGP" > /tmp/gpas_pkg.html
sed 's/<[^>]*>/ /g' /tmp/gpas_pkg.html | tr -s ' ' ' ' | grep -oE "gno.land/r/g14xvxs5[^ ]* .*" | head -c 500
echo
echo "=== mode banner ==="
grep -oE 'class="mode[^"]*"><strong>[^<]*</strong>[^<]{0,120}' /tmp/gpas_pkg.html | sed 's/<[^>]*>/ /g' | head -3
echo "=== qrender still not found? ==="
gnokey query "vm/qrender" -remote "$RPC" -data "$PKGP:" 2>&1 | grep -E "Data:|count:" | head -2
