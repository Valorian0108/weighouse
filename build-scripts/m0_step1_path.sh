#!/usr/bin/env bash
# M0 setup step 1: Go PATH wiring (idempotent)
set -u
BASHRC="$HOME/.bashrc"
if ! grep -q "GOROOT=" "$BASHRC"; then
  {
    echo ""
    echo "# gno toolchain (added by M0 setup)"
    echo 'export GOROOT="$HOME/.local/go"'
    echo 'export PATH="$GOROOT/bin:$HOME/.gno/bin:$PATH"'
  } >> "$BASHRC"
  echo "APPENDED: PATH lines added to .bashrc"
else
  echo "SKIP: GOROOT already in .bashrc"
fi
echo "--- last 4 lines of .bashrc ---"
tail -4 "$BASHRC"
echo "--- go check ---"
"$HOME/.local/go/bin/go" version
