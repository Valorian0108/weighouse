#!/usr/bin/env bash
# M1 fix: provide GNOROOT (gno stdlib source) for the prebuilt binaries
set -e
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
SRC="$HOME/gno-src"
if [ ! -d "$SRC/gnovm/stdlibs" ]; then
  echo "=== cloning gnolang/gno v1.8.0 (shallow) into $SRC ==="
  rm -rf "$SRC"
  git clone --depth 1 --branch v1.8.0 https://github.com/gnolang/gno "$SRC"
else
  echo "SKIP: $SRC already present"
fi
grep -q "GNOROOT=" "$HOME/.bashrc" || {
  echo 'export GNOROOT="$HOME/gno-src"' >> "$HOME/.bashrc"
  echo "APPENDED GNOROOT to .bashrc"
}
echo "=== verify stdlib now findable ==="
ls "$SRC/gnovm/stdlibs" | head -5
export GNOROOT="$SRC"
gno env GNOROOT
echo "M1_GNOROOT_DONE"
