#!/usr/bin/env bash
# Verify maketx send flag surface from v1.8.0 source on disk (discipline #1: primary sources)
echo "=== keyscli send command source ==="
f=$(find "$HOME/gno-src" -path '*keyscli*' -name '*.go' 2>/dev/null | xargs grep -ln 'maketx send\|newSendCmd\|cmdSend' 2>/dev/null | head -2)
echo "file(s): $f"
for x in $f; do
  echo "--- $x ---"
  grep -n 'FlagSet\|String(\|Bool(\|Int64(\|Usage\|Use:' "$x" | head -40
done
echo "=== binary help (authoritative runtime surface) ==="
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
gnokey maketx send --help 2>&1 | head -30
echo VERIFY_DONE
