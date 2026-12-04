#!/usr/bin/env bash
export PATH="$PATH:/home/user_realz/.local/go/bin"
cd "/mnt/c/Users/USER/computing  logic/gfeed/bot"
go test ./submit/ -run TestValidateOnyxFee -v 2>&1 | tail -15
