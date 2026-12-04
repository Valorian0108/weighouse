#!/usr/bin/env bash
# M0 setup step 2: Gno toolchain (official installer, builds from source)
set -x
export GOROOT="$HOME/.local/go"
export PATH="$GOROOT/bin:$HOME/.gno/bin:$PATH"
curl -fsSL https://raw.githubusercontent.com/gnolang/gno/master/misc/install.sh | sh
echo "--- versions ---"
"$HOME/.gno/bin/gno" version
"$HOME/.gno/bin/gnokey" version
ls -la "$HOME/.gno/bin"
echo "M0_STEP2_DONE"
