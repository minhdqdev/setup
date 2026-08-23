#!/usr/bin/env bash
# Package manager abstraction over the manifest in packages/manifest.psv.

SETUP_MANIFEST="${SETUP_ROOT}/packages/manifest.psv"

# trim leading/trailing whitespace
_trim() { printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'; }

# manifest_field <name> <column-index>  (1=name 2=check 3=profiles 4=linux 5=macos)
manifest_field() {
  local want="$1" col="$2"
  awk -F'|' -v want="$want" -v col="$col" '
    /^[[:space:]]*#/ || NF < 5 { next }
    { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $1)
      if ($1 == want) { v = $col; gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); print v; exit } }
  ' "$SETUP_MANIFEST"
}

# All tool names matching the active profiles, in manifest order.
manifest_tools_for_profiles() {
  local profiles="$1"
  awk -F'|' -v want="$profiles" '
    /^[[:space:]]*#/ || NF < 5 { next }
    {
      name = $1; profs = $3
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", name)
      gsub(/[[:space:]]/, "", profs)
      n = split(profs, tp, ",")
      m = split(want, wp, ",")
      for (i = 1; i <= n; i++) for (j = 1; j <= m; j++)
        if (tp[i] == wp[j]) { print name; next }
    }
  ' "$SETUP_MANIFEST"
}

tool_check_cmd() { manifest_field "$1" 2; }

# The source spec for this platform, e.g. "apt:ripgrep".
tool_source_spec() {
  if is_macos; then manifest_field "$1" 5; else manifest_field "$1" 4; fi
}

tool_source() { printf '%s' "${1%%:*}"; }
tool_package() { printf '%s' "${1#*:}"; }

# Is the tool already usable? Uses the manifest's check command.
tool_installed() {
  local name="$1" cmd
  cmd="$(tool_check_cmd "$name")"
  [ -n "$cmd" ] || return 1
  have "$cmd"
}

# ------------------------------------------------------------------- apt ------

_APT_UPDATED=0

apt_refresh() {
  [ "$_APT_UPDATED" = 1 ] && return 0
  is_check || ensure_sudo || return 1
  _APT_UPDATED=1
  # Skip the refresh when the lists were updated recently; apt-get update is slow
  # and re-running setup should not pay for it every time.
  local stamp=/var/lib/apt/periodic/update-success-stamp
  local lists=/var/lib/apt/lists
  local age=999999 ref
  if [ -d "$lists" ]; then
    ref=$(find "$lists" -maxdepth 1 -name '*Release' -newermt '-24 hours' -print -quit 2>/dev/null || true)
    [ -n "$ref" ] && age=0
  fi
  [ -f "$stamp" ] && age=0
  if [ "$age" = 0 ]; then
    log_debug "apt lists are fresh, skipping update"
    return 0
  fi
  run_cmd "apt-get update" as_root apt-get update -qq
}

apt_install() {
  [ $# -eq 0 ] && return 0
  is_check || ensure_sudo || return 1
  apt_refresh || return 1
  run_cmd "apt-get install: $*" as_root env DEBIAN_FRONTEND=noninteractive \
    apt-get install -y -qq --no-install-recommends "$@"
}

# ------------------------------------------------------------------ brew ------

brew_bin() {
  if have brew; then command -v brew; return 0; fi
  for c in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
    [ -x "$c" ] && { printf '%s' "$c"; return 0; }
  done
  return 1
}

brew_install() {
  [ $# -eq 0 ] && return 0
  local brew; brew="$(brew_bin)" || { log_fail "Homebrew missing, cannot install: $*"; return 1; }
  run_cmd "brew install: $*" "$brew" install "$@"
}

brew_install_cask() {
  [ $# -eq 0 ] && return 0
  local brew; brew="$(brew_bin)" || { log_fail "Homebrew missing, cannot install cask: $*"; return 1; }
  run_cmd "brew install --cask: $*" "$brew" install --cask "$@"
}

# --------------------------------------------------------------- planning -----

# Install every tool in the active profiles. Missing packages are batched into a
# single apt/brew invocation, which is far faster than one call per tool.
pkg_ensure_profiles() {
  local profiles="$1"
  local apt_list="" brew_list="" cask_list="" special_list=""
  local name spec src pkg cmd

  for name in $(manifest_tools_for_profiles "$profiles"); do
    spec="$(tool_source_spec "$name")"
    src="$(tool_source "$spec")"
    pkg="$(tool_package "$spec")"
    cmd="$(tool_check_cmd "$name")"

    if [ "$src" = skip ]; then
      log_debug "$name: not applicable on $SETUP_OS"
      continue
    fi
    if tool_installed "$name"; then
      log_ok "$name ($(command -v "$cmd"))"
      continue
    fi
    case "$src" in
      apt)     apt_list="$apt_list $pkg" ;;
      brew)    brew_list="$brew_list $pkg" ;;
      cask)    cask_list="$cask_list $pkg" ;;
      special) special_list="$special_list $name" ;;
      *)       log_fail "$name: unknown source '$src' in manifest" ;;
    esac
  done

  if is_linux && [ -n "$apt_list" ]; then
    # shellcheck disable=SC2086
    apt_install $apt_list
  elif [ -n "$apt_list" ]; then
    log_warn "apt packages requested on macOS, ignoring:$apt_list"
  fi
  # shellcheck disable=SC2086
  [ -n "$brew_list" ] && brew_install $brew_list
  # shellcheck disable=SC2086
  [ -n "$cask_list" ] && brew_install_cask $cask_list

  for name in $special_list; do
    if command -v "install_${name}" >/dev/null 2>&1 || declare -f "install_${name}" >/dev/null 2>&1; then
      "install_${name}"
    else
      log_fail "$name is marked special: but no install_${name} function is defined"
    fi
  done
  return 0
}
