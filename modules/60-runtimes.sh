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
  _runtimes_check_nvm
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
  _runtimes_check_nvm
  return $rc
}

_runtimes_list() {
  [ -f "$RUNTIMES_FILE" ] || return 0
  grep -vE '^\s*(#|$)' "$RUNTIMES_FILE"
}

_mise_use_global() {
  local tool="$1" name="${1%@*}"
  # Satisfied only when the tool is both pinned in the global config *and*
  # actually installed. Checking the pin alone would report success for a config
  # entry whose runtime was never downloaded, and the install would be skipped
  # forever.
  if mise ls --global 2>/dev/null | awk '{print $1}' | grep -qx "$name" \
     && mise which "$name" >/dev/null 2>&1; then
    log_ok "mise: $name $(mise ls --global 2>/dev/null | awk -v n="$name" '$1 == n {print $2}')"
    return 0
  fi
  run_cmd "mise use --global $tool" mise use --global --yes "$tool"
}

# mise owns node here. nvm left installed alongside it is not harmless: both put
# a node on PATH, so which one wins depends on shell init order, and global npm
# packages installed under one are invisible to the other.
#
# Removing ~/.nvm is deliberately not automatic - it is the user's data, and a
# setup script should not delete a runtime behind their back.
_runtimes_check_nvm() {
  [ -d "$HOME/.nvm" ] || return 0

  log_warn "nvm is still installed at ~/.nvm; mise now manages node"
  local globals
  globals="$(_nvm_global_packages)"
  if [ -n "$globals" ]; then
    log_warn "    reinstall these global packages under mise's node first:"
    local pkg
    for pkg in $globals; do log_warn "        npm install -g $pkg"; done
  fi
  log_warn "    then remove the NVM_DIR block from ~/.zshrc and:  rm -rf ~/.nvm"
}

# Global packages under any nvm-managed node, excluding the ones npm ships with.
# Scoped packages live one level deeper (@scope/name), so those are descended
# into rather than reported as a bare "@scope".
_nvm_global_packages() {
  local dir entry scoped name
  for dir in "$HOME"/.nvm/versions/node/*/lib/node_modules; do
    [ -d "$dir" ] || continue
    for entry in "$dir"/*; do
      [ -d "$entry" ] || continue
      name="$(basename "$entry")"
      case "$name" in
        npm|corepack) continue ;;
        @*)
          for scoped in "$entry"/*; do
            [ -d "$scoped" ] && printf '%s/%s\n' "$name" "$(basename "$scoped")"
          done
          ;;
        *) printf '%s\n' "$name" ;;
      esac
    done
  done | sort -u
}
