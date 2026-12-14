#!/usr/bin/env bash
# Read-only: what build/deploy tooling is available for the Railway feeder?
# Decides whether I can test a Docker build locally and whether the Railway CLI
# is already installed (owner still has to `railway login` with their account).
set -uo pipefail
echo "=== docker (WSL) ==="
if command -v docker >/dev/null 2>&1; then
  docker version --format 'client {{.Client.Version}} / server {{.Server.Version}}' 2>&1 | head -2
else
  echo "docker: NOT on PATH in WSL"
fi
echo "=== docker.exe (Windows via WSL interop) ==="
if command -v docker.exe >/dev/null 2>&1; then docker.exe --version 2>&1 | head -1; else echo "docker.exe: not found"; fi
echo "=== railway CLI (WSL) ==="
if command -v railway >/dev/null 2>&1; then railway --version 2>&1 | head -1; else echo "railway: NOT on PATH in WSL"; fi
echo "=== railway.exe (Windows) ==="
if command -v railway.exe >/dev/null 2>&1; then railway.exe --version 2>&1 | head -1; else echo "railway.exe: not found"; fi
echo "=== go (for building the feeder binary) ==="
export PATH="$HOME/.local/go/bin:$PATH"; go version 2>&1 | head -1
echo TOOLCHAIN_CHECK_DONE
