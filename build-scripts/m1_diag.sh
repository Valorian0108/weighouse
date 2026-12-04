#!/usr/bin/env bash
echo "=== who listens on 26657 / 8888 ==="
ss -tlnp 2>/dev/null | grep -E "26657|8888" || echo "(none in this netns)"
echo "=== gnodev log head ==="
head -40 /tmp/gnodev.log
echo "=== gnodev proc ==="
ps aux | grep -i gnodev | grep -v grep | head -5
