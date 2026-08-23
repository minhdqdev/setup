#!/usr/bin/env bash
# desc: language runtimes (node, python, go) through mise

RUNTIMES_FILE="$SETUP_ROOT/packages/runtimes.txt"

mod_runtimes_apply() {
  have mise || { log_skip "mise not installed, skipping runtimes"; return 0; }
  in_list dev "$SETUP_PROFILES" || { log_skip "runtimes need the 'dev' profile"; return 0; }

  local tool
  for tool in $(_runtimes_list); do
    _mise_use_global "$tool"
  done
  _runtimes_legacy_warning
}

mod_runtimes_verify() {
  have mise || { log_warn "mise missing; runtimes unmanaged"; return 0; }
  local tool name rc=0
  for tool in $(_runtimes_list); do
    name="${tool%@*}"
    if mise which "$name" >/dev/null 2>&1; then
      log_ok "$(printf '%-8s %s' "$name" "$(mise which "$name" 2>/dev/null)")"
    else
      log_fail "$name not installed by mise"; rc=1
    fi
  done
  return $rc
}

_runtimes_list() {
  [ -f "$RUNTIMES_FILE" ] || return 0
  grep -vE '^\s*(#|$)' "$RUNTIMES_FILE"
}

_mise_use_global() {
  local tool="$1" name="${1%@*}"
  # `mise ls --global` reports what is already pinned; skip the (slow) install
  # when the requested tool is present.
  if mise ls --global 2>/dev/null | awk '{print $1}' | grep -qx "$name"; then
    log_ok "mise: $name already pinned globally"
    return 0
  fi
  run_cmd "mise use --global $tool" mise use --global --yes "$tool"
}

# The old ad-hoc version managers keep working, but having both on PATH makes
# "which node" depend on shell init order, which is a confusing class of bug.
_runtimes_legacy_warning() {
  if [ -d "$HOME/.nvm" ] && have mise; then
    log_warn "both nvm (~/.nvm) and mise manage node; PATH order decides which wins"
    log_warn "    consider removing the nvm block from ~/.zshrc once mise's node works"
  fi
}
