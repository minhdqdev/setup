#!/usr/bin/env bash
#
# ubuntu entry point.
#
#   cd ubuntu && ./setup.sh --check
#   cd ubuntu && ./setup.sh
#
# This is a thin guard around ../setup.sh: it refuses to run if the machine is
# not actually ubuntu, so a wrong-directory mistake cannot half-configure a box.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SETUP_ROOT="$(dirname "$HERE")"
export SETUP_EXPECT_OS="ubuntu"

exec "$SETUP_ROOT/setup.sh" "$@"
