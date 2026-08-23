#!/usr/bin/env bash
#
# wsl2 entry point.
#
#   cd wsl2 && ./setup.sh --check
#   cd wsl2 && ./setup.sh
#
# This is a thin guard around ../setup.sh: it refuses to run if the machine is
# not actually wsl2, so a wrong-directory mistake cannot half-configure a box.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SETUP_ROOT="$(dirname "$HERE")"
export SETUP_EXPECT_OS="wsl2"

exec "$SETUP_ROOT/setup.sh" "$@"
