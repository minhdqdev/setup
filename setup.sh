#!/usr/bin/env bash
#
# Entry point. Detects the platform and runs the matching setup.
# Safe to run repeatedly: see lib/idem.sh for the idempotency primitives.
#
#   ./setup.sh --check     dry run, writes nothing
#   ./setup.sh             apply the core + dev profiles
#   ./setup.sh --help      all options

set -euo pipefail

SETUP_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SETUP_ROOT

# bash 3.2 is what stock macOS ships; everything here stays compatible with it.
if [ -z "${BASH_VERSION:-}" ]; then
  echo "error: this script requires bash (try: bash setup.sh)" >&2
  exit 1
fi

# shellcheck source=lib/log.sh
. "$SETUP_ROOT/lib/log.sh"
# shellcheck source=lib/os.sh
. "$SETUP_ROOT/lib/os.sh"
# shellcheck source=lib/idem.sh
. "$SETUP_ROOT/lib/idem.sh"
# shellcheck source=lib/pkg.sh
. "$SETUP_ROOT/lib/pkg.sh"
# shellcheck source=lib/core.sh
. "$SETUP_ROOT/lib/core.sh"

main "$@"
