#!/usr/bin/env bash
#
# macos entry point.
#
#   cd macos && ./setup.sh --check
#   cd macos && ./setup.sh
#
# This is a thin guard around ../setup.sh: it refuses to run if the machine is
# not actually macos, so a wrong-directory mistake cannot half-configure a box.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SETUP_ROOT="$(dirname "$HERE")"
export SETUP_EXPECT_OS="macos"

exec "$SETUP_ROOT/setup.sh" "$@"
