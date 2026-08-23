#!/usr/bin/env bash
# desc: zsh, oh-my-zsh, plugins and a managed block in ~/.zshrc

OMZ_DIR="$HOME/.oh-my-zsh"
OMZ_CUSTOM="$OMZ_DIR/custom"

mod_shell_apply() {
  _shell_install_omz
  _shell_install_omz_plugins
  _shell_install_theme
  _shell_zshrc_block
  _shell_default_shell
}

mod_shell_verify() {
  local rc=0
  have zsh && log_ok "zsh $(zsh --version | awk '{print $2}')" || { log_fail "zsh missing"; rc=1; }
  [ -d "$OMZ_DIR" ] && log_ok "oh-my-zsh installed" || { log_fail "oh-my-zsh missing"; rc=1; }
  local p
  for p in zsh-autosuggestions zsh-syntax-highlighting; do
    if [ -d "$OMZ_CUSTOM/plugins/$p" ]; then log_ok "plugin $p"; else log_fail "plugin $p missing"; rc=1; fi
  done
  if [ -f "$HOME/.zshrc" ] && grep -q 'setup:shell' "$HOME/.zshrc"; then
    log_ok "$(tilde "$HOME/.zshrc") managed block present"
  else
    log_fail "$(tilde "$HOME/.zshrc") managed block missing"; rc=1
  fi
  case "${SHELL:-}" in
    */zsh) log_ok "login shell is zsh" ;;
    *)     log_warn "login shell is ${SHELL:-unknown}, not zsh" ;;
  esac
  return $rc
}

_shell_install_omz() {
  if [ -d "$OMZ_DIR" ]; then
    log_ok "oh-my-zsh at $(tilde "$OMZ_DIR")"
    return 0
  fi
  log_changed "install oh-my-zsh"
  is_check && return 0
  # --unattended stops the installer from launching zsh and rewriting .zshrc.
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c \
    "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended \
    || { log_fail "oh-my-zsh install failed"; return 1; }
}

_shell_install_omz_plugins() {
  [ -d "$OMZ_DIR" ] || { log_skip "oh-my-zsh not installed yet, skipping plugins"; return 0; }
  _clone_plugin zsh-autosuggestions     https://github.com/zsh-users/zsh-autosuggestions
  _clone_plugin zsh-syntax-highlighting https://github.com/zsh-users/zsh-syntax-highlighting
}

_clone_plugin() {
  local name="$1" url="$2" dest="$OMZ_CUSTOM/plugins/$1"
  if [ -d "$dest/.git" ]; then
    log_ok "plugin $name"
    return 0
  fi
  log_changed "clone plugin $name"
  is_check && return 0
  ensure_dir "$OMZ_CUSTOM/plugins" >/dev/null
  git clone --depth 1 "$url" "$dest" >/dev/null 2>&1 \
    || { log_fail "failed to clone $name"; return 1; }
}

_shell_install_theme() {
  local src="$SETUP_ROOT/dotfiles/zsh-theme/robbyrussell-custom.zsh-theme"
  [ -f "$src" ] || return 0
  [ -d "$OMZ_DIR" ] || return 0
  ensure_dir "$OMZ_CUSTOM/themes" >/dev/null
  ensure_symlink "$src" "$OMZ_CUSTOM/themes/robbyrussell-custom.zsh-theme"
}

# The managed block is deliberately small: it sets the oh-my-zsh essentials and
# then sources dotfiles/shell/*.sh from this repo. Editing a fragment there takes
# effect on every machine without touching ~/.zshrc again.
_shell_zshrc_block() {
  ensure_block "$HOME/.zshrc" shell <<EOF
export SETUP_ROOT="$SETUP_ROOT"

# Load oh-my-zsh only if the rest of this .zshrc has not already done so.
# Sourcing it twice doubles every plugin's startup cost and re-registers hooks.
if [ -n "\${ZSH_VERSION:-}" ] && ! typeset -f omz >/dev/null 2>&1; then
  export ZSH="\$HOME/.oh-my-zsh"
  ZSH_THEME="robbyrussell-custom"
  plugins=(git zsh-autosuggestions zsh-syntax-highlighting)
  [ -r "\$ZSH/oh-my-zsh.sh" ] && . "\$ZSH/oh-my-zsh.sh"
fi

for _f in "\$SETUP_ROOT"/dotfiles/shell/*.sh; do
  [ -r "\$_f" ] && . "\$_f"
done
unset _f

# Machine-specific overrides and secrets, both outside version control.
[ -r "\$HOME/.config/setup/local.sh" ]    && . "\$HOME/.config/setup/local.sh"
[ -r "\$HOME/.config/setup/secrets.env" ] && . "\$HOME/.config/setup/secrets.env"
EOF
}

_shell_default_shell() {
  local zsh_path
  zsh_path="$(command -v zsh 2>/dev/null)" || { log_skip "zsh not installed, leaving login shell alone"; return 0; }
  case "${SHELL:-}" in
    */zsh) log_ok "login shell is already zsh"; return 0 ;;
  esac
  # chsh needs the shell to be listed in /etc/shells or it refuses.
  if [ -f /etc/shells ] && ! grep -qxF "$zsh_path" /etc/shells; then
    log_changed "register $zsh_path in /etc/shells"
    is_check || printf '%s\n' "$zsh_path" | as_root tee -a /etc/shells >/dev/null
  fi
  log_changed "set login shell to $zsh_path"
  is_check && return 0
  # chsh can prompt for a password; failing here is not fatal to the rest.
  chsh -s "$zsh_path" 2>/dev/null \
    || log_warn "could not change the login shell automatically; run: chsh -s $zsh_path"
}
