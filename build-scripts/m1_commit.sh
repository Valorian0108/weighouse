#!/usr/bin/env bash
cd "/mnt/c/Users/USER/computing  logic/gfeed" || exit 1
git add -A
git -c user.name="valorian0108" commit -m "M1: live on Onyx — idempotent deploy.sh, activation diagnostics, measured gpas wait logged" 2>&1 | tail -4
git log --oneline | head -3
