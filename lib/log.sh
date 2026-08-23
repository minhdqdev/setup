#!/usr/bin/env bash
# shellcheck disable=SC2034  # colour variables are consumed by the other sourced files
# Logging, colours and the change counters that make `--check` meaningful.
# Targets bash 3.2 so it runs on a stock macOS shell.

: "${SETUP_COLOR:=auto}"

if [ "$SETUP_COLOR" = always ] || { [ "$SETUP_COLOR" = auto ] && [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; }; then
  C_RESET=$'\033[0m'; C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
  C_BLUE=$'\033[34m'; C_CYAN=$'\033[36m'
else
  C_RESET=; C_DIM=; C_BOLD=; C_RED=; C_GREEN=; C_YELLOW=; C_BLUE=; C_CYAN=
fi

# Counters drive the exit status of --check and the final summary.
SETUP_CHANGED=0
SETUP_OK=0
SETUP_FAILED=0
SETUP_SKIPPED=0

log_section() {
  printf '\n%s==>%s %s%s%s\n' "$C_BLUE" "$C_RESET" "$C_BOLD" "$*" "$C_RESET"
}

log_info()  { printf '    %s\n' "$*"; }
log_debug() { [ "${SETUP_VERBOSE:-0}" = 1 ] && printf '    %s%s%s\n' "$C_DIM" "$*" "$C_RESET" || true; }

# ok: state already correct, nothing done.
log_ok() {
  SETUP_OK=$((SETUP_OK + 1))
  printf '    %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"
}

# changed: we mutated the system (or would have, under --check).
log_changed() {
  SETUP_CHANGED=$((SETUP_CHANGED + 1))
  if is_check; then
    printf '    %s~%s %s %s(would change)%s\n' "$C_YELLOW" "$C_RESET" "$*" "$C_DIM" "$C_RESET"
  else
    printf '    %s+%s %s\n' "$C_YELLOW" "$C_RESET" "$*"
  fi
}

log_skip() {
  SETUP_SKIPPED=$((SETUP_SKIPPED + 1))
  printf '    %s-%s %s\n' "$C_DIM" "$C_RESET" "$*"
}

log_warn() { printf '    %s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }

log_fail() {
  SETUP_FAILED=$((SETUP_FAILED + 1))
  printf '    %s✗%s %s\n' "$C_RED" "$C_RESET" "$*" >&2
}

die() {
  printf '\n%serror:%s %s\n' "$C_RED" "$C_RESET" "$*" >&2
  exit 1
}

log_summary() {
  printf '\n%s%s%s\n' "$C_BOLD" "────────────────────────────────────────" "$C_RESET"
  if is_check; then
    printf '%schanged%s %d pending   %sok%s %d   %sskipped%s %d   %sfailed%s %d\n' \
      "$C_YELLOW" "$C_RESET" "$SETUP_CHANGED" "$C_GREEN" "$C_RESET" "$SETUP_OK" \
      "$C_DIM" "$C_RESET" "$SETUP_SKIPPED" "$C_RED" "$C_RESET" "$SETUP_FAILED"
  else
    printf '%schanged%s %d   %sok%s %d   %sskipped%s %d   %sfailed%s %d\n' \
      "$C_YELLOW" "$C_RESET" "$SETUP_CHANGED" "$C_GREEN" "$C_RESET" "$SETUP_OK" \
      "$C_DIM" "$C_RESET" "$SETUP_SKIPPED" "$C_RED" "$C_RESET" "$SETUP_FAILED"
  fi
}
