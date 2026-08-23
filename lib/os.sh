#!/usr/bin/env bash
# Platform detection. Sets SETUP_OS, SETUP_ARCH, SETUP_PKG and friends.

detect_os() {
  SETUP_KERNEL=$(uname -s)
  SETUP_ARCH=$(uname -m)
  case "$SETUP_ARCH" in
    x86_64|amd64) SETUP_ARCH=x86_64 ;;
    aarch64|arm64) SETUP_ARCH=arm64 ;;
  esac

  case "$SETUP_KERNEL" in
    Darwin)
      SETUP_OS=macos
      SETUP_OS_VERSION=$(sw_vers -productVersion 2>/dev/null || echo unknown)
      SETUP_PKG=brew
      ;;
    Linux)
      SETUP_OS_VERSION=unknown
      SETUP_DISTRO=unknown
      if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        SETUP_DISTRO="${ID:-unknown}"
        SETUP_DISTRO_LIKE="${ID_LIKE:-}"
        SETUP_OS_VERSION="${VERSION_ID:-unknown}"
      fi
      if is_wsl; then
        SETUP_OS=wsl2
      else
        SETUP_OS=ubuntu
      fi
      SETUP_PKG=apt
      ;;
    *)
      die "unsupported kernel: $SETUP_KERNEL (this repo covers macOS, Ubuntu and WSL2)"
      ;;
  esac
  export SETUP_OS SETUP_ARCH SETUP_PKG SETUP_OS_VERSION
}

is_wsl() {
  [ -n "${WSL_DISTRO_NAME:-}" ] && return 0
  grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null && return 0
  return 1
}

is_macos() { [ "$SETUP_OS" = macos ]; }
is_linux() { [ "$SETUP_OS" = ubuntu ] || [ "$SETUP_OS" = wsl2 ]; }

# True when the running distro is apt-based, so we fail loudly on dnf/pacman
# rather than silently doing nothing.
assert_supported_linux() {
  is_linux || return 0
  case "${SETUP_DISTRO:-}:${SETUP_DISTRO_LIKE:-}" in
    ubuntu:*|debian:*|*:*debian*|*:*ubuntu*) return 0 ;;
  esac
  die "distro '${SETUP_DISTRO}' is not apt-based; only Ubuntu/Debian are supported"
}

have() { command -v "$1" >/dev/null 2>&1; }

# Does this user have a usable sudo? Non-interactive check so --check never blocks.
has_sudo() {
  [ "$(id -u)" = 0 ] && return 0
  have sudo || return 1
  sudo -n true 2>/dev/null && return 0
  # A password-prompting sudo still counts as available; we only avoid it in --check.
  return 0
}

as_root() {
  if [ "$(id -u)" = 0 ]; then
    "$@"
  else
    sudo "$@"
  fi
}

# Acquire (and cache) sudo credentials before the first privileged step.
#
# Without this, a sudo that wants a password fails instantly under a captured
# stdout, every apt call silently no-ops, and the run reports success while
# having installed nothing.
ensure_sudo() {
  [ "$(id -u)" = 0 ] && return 0
  if ! have sudo; then
    log_fail "sudo is required for package installation but is not installed"
    return 1
  fi
  # Already root-equivalent or credentials still cached.
  sudo -n true 2>/dev/null && return 0

  if [ -t 0 ] && [ -t 1 ]; then
    log_info "sudo password required to install system packages"
    if sudo -v; then
      return 0
    fi
    log_fail "sudo authentication failed"
    return 1
  fi

  log_fail "sudo needs a password but this is not an interactive terminal"
  log_warn "    run from a terminal, or pre-authorise first:  sudo -v"
  return 1
}
