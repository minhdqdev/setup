#!/usr/bin/env bash
# desc: Ghostty config symlinked from the standard XDG location

# Ghostty auto-discovers $XDG_CONFIG_HOME/ghostty/config on every platform,
# macOS included, with no extra config-file pointer needed.
_ghostty_xdg_config() {
  printf '%s' "${XDG_CONFIG_HOME:-$HOME/.config}/ghostty/config"
}

mod_ghostty_apply() {
  have ghostty || { log_skip "ghostty not installed yet"; return 0; }

  local xdg
  xdg="$(_ghostty_xdg_config)"
  ensure_dir "$(dirname "$xdg")" >/dev/null
  ensure_symlink "$SETUP_ROOT/dotfiles/ghostty/config" "$xdg"
}

mod_ghostty_verify() {
  local rc=0 xdg
  have ghostty || { log_fail "ghostty missing"; return 1; }
  log_ok "ghostty $(ghostty --version | head -1 | awk '{print $2}')"

  xdg="$(_ghostty_xdg_config)"
  if [ -L "$xdg" ] && [ "$(readlink "$xdg")" = "$SETUP_ROOT/dotfiles/ghostty/config" ]; then
    log_ok "$(tilde "$xdg") symlinked to the shared config"
  else
    log_fail "$(tilde "$xdg") not symlinked to the shared config"; rc=1
  fi
  return $rc
}
