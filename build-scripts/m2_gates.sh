#!/usr/bin/env bash
export PATH="$HOME/.local/go/bin:$HOME/.gno/bin:$PATH"
export GNOROOT="$HOME/gno-src"
cd "/mnt/c/Users/USER/computing  logic/gfeed/contracts/p/feedmath/v0" || exit 1
gno test -v . > /tmp/m2v.txt 2>&1
echo "result line:   $(tail -1 /tmp/m2v.txt)"
echo "top-level:     $(grep -cE '^--- PASS: ' /tmp/m2v.txt) passed"
echo "subtests:      $(grep -cE '^    --- PASS: ' /tmp/m2v.txt) passed"
echo "any failures:  $(grep -cE 'FAIL' /tmp/m2v.txt)"
echo "--- top-level test names ---"
grep -E "^--- PASS: " /tmp/m2v.txt | sed 's/^--- PASS: /  /; s/ (.*//'
