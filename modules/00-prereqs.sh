#!/usr/bin/env bash
# desc: compilers, Homebrew and the directories everything else assumes

mod_prereqs_apply() {
  ensure_dir "$HOME/.local/bin"
  ensure_dir "$HOME/.config"
  ensure_dir "$SETUP_STATE_DIR"

  if is_macos; then
    _prereq_xcode_clt
  else
    _prereq_build_essential
  fi
  _prereq_homebrew
}

mod_prereqs_verify() {
  if have cc || have gcc || have clang; then
    log_ok "C compiler present"
  else
    log_fail "no C compiler"
  fi
  if brew_bin >/dev/null 2>&1; then
    log_ok "Homebrew at $(brew_bin)"
  else
    log_warn "Homebrew not installed (needed for the tools apt cannot provide)"
  fi
  if [ -d "$HOME/.local/bin" ]; then
    log_ok "$(tilde "$HOME/.local/bin") exists"
  else
    log_fail "$(tilde "$HOME/.local/bin") missing"
  fi
}

_prereq_xcode_clt() {
  if xcode-select -p >/dev/null 2>&1; then
    log_ok "Xcode Command Line Tools installed"
    return 0
  fi
  log_changed "install Xcode Command Line Tools"
  is_check && return 0
  # This opens a GUI dialog; there is no supported headless path on macOS.
  xcode-select --install || true
  log_warn "finish the Xcode Command Line Tools dialog, then re-run this script"
}

_prereq_build_essential() {
  if have cc; then
    log_ok "C toolchain present ($(command -v cc))"
    return 0
  fi
  apt_install build-essential
}

_prereq_homebrew() {
  if brew_bin >/dev/null 2>&1; then
    log_ok "Homebrew at $(brew_bin)"
    return 0
  fi
  log_changed "install Homebrew"
  is_check && return 0

  if ! have curl; then
    is_linux && apt_install curl || die "curl is required to install Homebrew"
  fi
  # NONINTERACTIVE keeps the installer from prompting; it still needs sudo once.
  NONINTERACTIVE=1 /bin/bash -c \
    "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" \
    || { log_fail "Homebrew install failed"; return 1; }

  local brew; brew="$(brew_bin)" || { log_fail "Homebrew installed but not found on PATH"; return 1; }
  eval "$("$brew" shellenv)"
}
