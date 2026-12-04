#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
RPC="http://127.0.0.1:26657"
ALICE="g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh"
PKGP="gno.land/r/$ALICE/m1/counter/v0"
ENC=$(python3 -c "import urllib.parse;print(urllib.parse.quote('$PKGP:'))")
echo "=== abci_query vm/qrender ==="
curl -s "$RPC/abci_query?path=%22vm%2Fqrender%22&data=%22$ENC%22" | head -c 1200
echo
echo "=== gnoweb realm page (text extract) ==="
curl -s "http://127.0.0.1:8888/r/$ALICE/m1/counter/v0" | grep -oE "count:[^<]*|last caller:[^<]*|last height:[^<]*" | head -5
echo "M1_RENDER_CHECK_DONE"
