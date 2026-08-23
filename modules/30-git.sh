#!/usr/bin/env bash
# desc: git defaults via an [include], plus a global gitignore

mod_git_apply() {
  have git || { log_skip "git not installed yet"; return 0; }

  local shared="$SETUP_ROOT/dotfiles/git/gitconfig"
  ensure_dir "$HOME/.config/git" >/dev/null
  ensure_symlink "$SETUP_ROOT/dotfiles/git/ignore" "$HOME/.config/git/ignore"

  # An [include] leaves the user's own ~/.gitconfig (identity, credentials,
  # per-machine tweaks) untouched, and later sections still win over included
  # ones, so a local override always beats the shared default.
  _git_ensure_include "$shared"
  _git_identity_hint
  _git_optional_delta
}

mod_git_verify() {
  local rc=0
  have git || { log_fail "git missing"; return 1; }
  if git config --global --get-all include.path 2>/dev/null | grep -qxF "$SETUP_ROOT/dotfiles/git/gitconfig"; then
    log_ok "shared gitconfig included"
  else
    log_fail "shared gitconfig not included in $(tilde "$HOME/.gitconfig")"; rc=1
  fi
  local name email
  name="$(git config --global user.name || true)"
  email="$(git config --global user.email || true)"
  [ -n "$name" ]  && log_ok "user.name = $name"   || { log_warn "git user.name is unset"; }
  [ -n "$email" ] && log_ok "user.email = $email" || { log_warn "git user.email is unset"; }
  return $rc
}

_git_ensure_include() {
  local shared="$1"
  if git config --global --get-all include.path 2>/dev/null | grep -qxF "$shared"; then
    log_ok "$(tilde "$HOME/.gitconfig") already includes the shared config"
    return 0
  fi
  log_changed "add include.path=$(tilde "$shared") to ~/.gitconfig"
  is_check && return 0
  backup_file "$HOME/.gitconfig"
  git config --global --add include.path "$shared"
}

_git_identity_hint() {
  local name email
  name="$(git config --global user.name || true)"
  email="$(git config --global user.email || true)"
  if [ -z "$name" ] || [ -z "$email" ]; then
    log_warn "git identity incomplete; set it with:"
    log_warn "    git config --global user.name  'Your Name'"
    log_warn "    git config --global user.email 'you@example.com'"
  else
    log_ok "git identity: $name <$email>"
  fi
}

# delta is in the `extra` profile, so only wire it up when it is actually there.
_git_optional_delta() {
  if ! have delta; then
    log_debug "delta not installed, leaving the pager alone"
    return 0
  fi
  local cur
  cur="$(git config --global core.pager || true)"
  if [ "$cur" = delta ]; then
    log_ok "git pager is delta"
    return 0
  fi
  log_changed "set git core.pager to delta"
  is_check && return 0
  git config --global core.pager delta
  git config --global interactive.diffFilter 'delta --color-only'
  git config --global delta.navigate true
}
