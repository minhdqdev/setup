#!/usr/bin/env bash
# desc: tmux configuration via a managed block in ~/.tmux.conf

mod_tmux_apply() {
  have tmux || { log_skip "tmux not installed yet"; return 0; }

  # A managed block rather than a symlink, so any hand-written tmux settings
  # already in ~/.tmux.conf survive.
  ensure_block "$HOME/.tmux.conf" tmux <<EOF
source-file $SETUP_ROOT/dotfiles/tmux/tmux.conf
EOF

  _tmux_reload
}

mod_tmux_verify() {
  local rc=0
  have tmux || { log_fail "tmux missing"; return 1; }
  log_ok "tmux $(tmux -V | awk '{print $2}')"
  if [ -f "$HOME/.tmux.conf" ] && grep -q 'setup:tmux' "$HOME/.tmux.conf"; then
    log_ok "$(tilde "$HOME/.tmux.conf") managed block present"
  else
    log_fail "$(tilde "$HOME/.tmux.conf") managed block missing"; rc=1
  fi
  # Only a running server can report effective options.
  if tmux info >/dev/null 2>&1; then
    _tmux_check_option escape-time 10 -sg
    _tmux_check_option focus-events on -g
    _tmux_check_option set-clipboard external -g
  else
    log_skip "no tmux server running, cannot verify effective options"
  fi
  return $rc
}

_tmux_check_option() {
  local opt="$1" want="$2" scope="$3" cur
  cur="$(tmux show-options "$scope" "$opt" 2>/dev/null | awk '{print $2}')"
  if [ "$cur" = "$want" ]; then
    log_ok "tmux $opt = $cur"
  else
    log_warn "tmux $opt = ${cur:-unset} (expected $want; reload with: tmux source-file ~/.tmux.conf)"
  fi
}

_tmux_reload() {
  tmux info >/dev/null 2>&1 || { log_debug "no tmux server running, nothing to reload"; return 0; }
  is_check && { log_debug "would reload tmux config"; return 0; }
  if tmux source-file "$HOME/.tmux.conf" 2>/dev/null; then
    log_ok "reloaded the running tmux server"
  else
    log_warn "could not reload tmux; run: tmux source-file ~/.tmux.conf"
  fi
}
