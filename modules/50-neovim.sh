#!/usr/bin/env bash
# desc: LazyVim bootstrap, shared options, python provider venv

NVIM_CONFIG="$HOME/.config/nvim"

mod_neovim_apply() {
  have nvim || { log_skip "neovim not installed yet"; return 0; }
  _nvim_bootstrap_config
  _nvim_options_block
  _nvim_python_venv
  _nvim_sync_plugins
}

mod_neovim_verify() {
  local rc=0 ver
  have nvim || { log_fail "neovim missing"; return 1; }
  log_ok "neovim $(nvim --version | head -1 | awk '{print $2}')"
  [ -d "$NVIM_CONFIG" ] && log_ok "config at $(tilde "$NVIM_CONFIG")" || { log_fail "no nvim config"; rc=1; }
  if [ -f "$NVIM_CONFIG/lua/config/options.lua" ] && grep -q 'setup:nvim' "$NVIM_CONFIG/lua/config/options.lua"; then
    log_ok "shared options block present"
  else
    log_fail "shared options block missing"; rc=1
  fi
  local venv_py="$HOME/.local/share/nvim/venv/bin/python"
  if [ ! -x "$venv_py" ]; then
    log_warn "python provider venv missing"
  elif ver="$("$venv_py" -c 'import pynvim; v=pynvim.VERSION; print(f"{v.major}.{v.minor}.{v.patch}")' 2>/dev/null)"; then
    log_ok "python provider venv (pynvim $ver)"
  else
    log_fail "python provider venv exists but pynvim is not importable"
    rc=1
  fi
  # tree-sitter CLI and lazygit are what LazyVim's own :checkhealth complains about.
  have tree-sitter && log_ok "tree-sitter CLI present" || log_warn "tree-sitter CLI missing (LazyVim checkhealth will flag it)"
  have lazygit     && log_ok "lazygit present"         || log_warn "lazygit missing (<leader>gg will not work)"
  return $rc
}

_nvim_bootstrap_config() {
  if [ -e "$NVIM_CONFIG" ]; then
    log_ok "nvim config already present at $(tilde "$NVIM_CONFIG")"
    return 0
  fi
  log_changed "clone the LazyVim starter into $(tilde "$NVIM_CONFIG")"
  is_check && return 0
  git clone --depth 1 https://github.com/LazyVim/starter "$NVIM_CONFIG" >/dev/null 2>&1 \
    || { log_fail "failed to clone the LazyVim starter"; return 1; }
  # Drop the starter's git history so the config can be tracked by the user.
  rm -rf "$NVIM_CONFIG/.git"
}

_nvim_options_block() {
  local target="$NVIM_CONFIG/lua/config/options.lua"
  [ -d "$NVIM_CONFIG" ] || return 0
  is_check && [ ! -f "$target" ] && { log_changed "add shared options block to $(tilde "$target")"; return 0; }
  ensure_dir "$(dirname "$target")" >/dev/null
  # Lua comment syntax for the markers.
  ensure_block "$target" nvim '--' <<EOF
dofile("$SETUP_ROOT/dotfiles/nvim/options.lua")
EOF
}

# pynvim in a venv of its own: distro packages lag, and pip refuses to touch
# system site-packages on PEP 668 systems like Ubuntu 24.04.
_nvim_python_venv() {
  local venv="$HOME/.local/share/nvim/venv"
  if [ -x "$venv/bin/python" ] && "$venv/bin/python" -c 'import pynvim' 2>/dev/null; then
    log_ok "nvim python provider venv ready"
    return 0
  fi
  log_changed "create the nvim python provider venv with pynvim"
  is_check && return 0
  if have uv; then
    uv venv "$venv" >/dev/null 2>&1 && VIRTUAL_ENV="$venv" uv pip install -q pynvim >/dev/null 2>&1
  elif have python3; then
    python3 -m venv "$venv" >/dev/null 2>&1 && "$venv/bin/pip" install -q pynvim >/dev/null 2>&1
  else
    log_warn "no python3 available for the nvim provider venv"
    return 0
  fi
  [ -x "$venv/bin/python" ] || { log_fail "failed to create the nvim python venv"; return 1; }
}

# Only sync on a fresh config: on an existing one this would pull plugin updates
# the user did not ask for, which is not what "run setup again" should mean.
_nvim_sync_plugins() {
  local marker="$SETUP_STATE_DIR/nvim-synced"
  if [ -f "$marker" ]; then
    log_ok "plugins already bootstrapped (delete $(tilde "$marker") to force)"
    return 0
  fi
  log_changed "bootstrap nvim plugins (headless Lazy sync)"
  is_check && return 0
  if nvim --headless "+Lazy! sync" +qa >/dev/null 2>&1; then
    : > "$marker"
  else
    log_warn "headless plugin sync did not finish; open nvim and run :Lazy sync"
  fi
}
