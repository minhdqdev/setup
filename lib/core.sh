#!/usr/bin/env bash
# The runner: argument parsing, module discovery and dispatch.

SETUP_MODE=apply          # apply | check | doctor
SETUP_PROFILES=""
SETUP_ONLY=""
SETUP_SKIP=""
SETUP_VERBOSE=1
SETUP_INTERACTIVE=1
SETUP_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/setup"

usage() {
  cat <<EOF
${C_BOLD}setup${C_RESET} - idempotent development environment setup

${C_BOLD}USAGE${C_RESET}
    ./setup.sh [options]              macOS, Ubuntu/Debian and WSL2 are detected
                                      automatically

${C_BOLD}MODES${C_RESET}
    (default)          apply changes to reach the desired state
    --check            report what would change; writes nothing
    --doctor           verify the installed environment and report problems

${C_BOLD}OPTIONS${C_RESET}
    -p, --profile LIST comma-separated profiles (default: core,dev)
                       available: core, dev, cloud, extra, all
    -o, --only LIST    run only these modules
    -s, --skip LIST    skip these modules
    -l, --list         list available modules and profiles, then exit
    -v, --verbose      show the commands being run (default: on)
    -q, --quiet        hide command output; only show pass/fail summaries
    -y, --yes          don't ask before each module; run them all
    -h, --help         show this help

Modules are run interactively by default: each one asks for confirmation before
it applies anything (skipped automatically when stdin isn't a terminal, e.g. CI).
Answer 'a' at any prompt to stop asking and run everything remaining.

${C_BOLD}EXAMPLES${C_RESET}
    ./setup.sh --check                    # safe dry run, changes nothing
    ./setup.sh                            # core + dev
    ./setup.sh -p core,dev,cloud          # add the kubernetes/homelab stack
    ./setup.sh --only shell,tmux          # just the shell and tmux modules
    ./setup.sh --doctor                   # health check an existing machine

Running this repeatedly is safe by design: every step checks the current state
first and only acts when it differs. After a successful run, '--check' should
report zero pending changes.
EOF
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --check|--dry-run) SETUP_MODE=check ;;
      --doctor)          SETUP_MODE=doctor ;;
      -p|--profile)      SETUP_PROFILES="$2"; shift ;;
      --profile=*)       SETUP_PROFILES="${1#*=}" ;;
      -o|--only)         SETUP_ONLY="$2"; shift ;;
      --only=*)          SETUP_ONLY="${1#*=}" ;;
      -s|--skip)         SETUP_SKIP="$2"; shift ;;
      --skip=*)          SETUP_SKIP="${1#*=}" ;;
      -v|--verbose)      SETUP_VERBOSE=1 ;;
      -q|--quiet)        SETUP_VERBOSE=0 ;;
      -y|--yes)          SETUP_INTERACTIVE=0 ;;
      -l|--list)         SETUP_MODE=list ;;
      -h|--help)         usage; exit 0 ;;
      *)                 die "unknown option: $1 (try --help)" ;;
    esac
    shift
  done
  [ -n "$SETUP_PROFILES" ] || SETUP_PROFILES="core,dev"
  [ "$SETUP_PROFILES" = all ] && SETUP_PROFILES="core,dev,cloud,extra"
  export SETUP_MODE SETUP_PROFILES SETUP_VERBOSE SETUP_INTERACTIVE
}

# Ask before running a module. Returns 0 to run it, 1 to skip. Auto-yes when
# not interactive, not in apply mode, or stdin isn't a terminal (CI/pipes).
module_confirm() {
  local name="$1" desc="$2" ans
  [ "$SETUP_MODE" = apply ] || return 0
  [ "$SETUP_INTERACTIVE" = 1 ] || return 0
  [ -t 0 ] || return 0
  while true; do
    printf '    %s?%s run module %s%s%s%s%s %s[Y/n/a/q]%s ' \
      "$C_CYAN" "$C_RESET" "$C_BOLD" "$name" "$C_RESET" \
      "$C_DIM" "${desc:+ - $desc}" "$C_RESET" "$C_RESET"
    read -r ans
    case "$ans" in
      ''|y|Y) return 0 ;;
      n|N)    return 1 ;;
      a|A)    SETUP_INTERACTIVE=0; return 0 ;;
      q|Q)    printf '\naborted by user\n'; exit 130 ;;
      *)      printf '    please answer y, n, a (all) or q (quit)\n' ;;
    esac
  done
}

# Module files are modules/NN-name.sh; NN fixes the order, name is the handle.
module_files() { ls "$SETUP_ROOT"/modules/[0-9][0-9]-*.sh 2>/dev/null | sort; }
module_name_of() { local b; b="$(basename "$1" .sh)"; printf '%s' "${b#*-}"; }

in_list() {
  local needle="$1" list="$2" item
  local IFS=','
  for item in $list; do [ "$item" = "$needle" ] && return 0; done
  return 1
}

list_modules() {
  printf '%sModules%s (in run order)\n' "$C_BOLD" "$C_RESET"
  local f name desc
  for f in $(module_files); do
    name="$(module_name_of "$f")"
    desc="$(sed -n 's/^# desc: //p' "$f" | head -1)"
    printf '    %-12s %s\n' "$name" "$desc"
  done
  printf '\n%sProfiles%s\n' "$C_BOLD" "$C_RESET"
  printf '    %-12s %s\n' core  'baseline shell tools (git, zsh, tmux, ripgrep, fd, fzf, ...)'
  printf '    %-12s %s\n' dev   'editor and language tooling (neovim, mise, uv, gh, lazygit)'
  printf '    %-12s %s\n' cloud 'kubernetes and homelab ops (kubectl, helm, argocd, k9s, ansible)'
  printf '    %-12s %s\n' extra 'optional quality of life (eza, zoxide, delta, yq, htop)'
}

run_modules() {
  local f name fn
  for f in $(module_files); do
    name="$(module_name_of "$f")"
    [ -n "$SETUP_ONLY" ] && ! in_list "$name" "$SETUP_ONLY" && continue
    [ -n "$SETUP_SKIP" ] &&   in_list "$name" "$SETUP_SKIP" && { log_skip "module $name (skipped)"; continue; }

    if [ "$SETUP_MODE" = doctor ]; then
      fn="mod_${name}_verify"
    else
      fn="mod_${name}_apply"
    fi
    if ! declare -f "$fn" >/dev/null 2>&1; then
      [ "$SETUP_MODE" = doctor ] && log_debug "module $name has no verify step"
      continue
    fi
    log_section "$name"
    if ! module_confirm "$name" "$(sed -n 's/^# desc: //p' "$f" | head -1)"; then
      log_skip "module $name (skipped by user)"
      continue
    fi
    # A failing module must not abort the whole run; report and carry on so one
    # broken step cannot leave the machine half configured.
    if ! "$fn"; then
      log_fail "module $name did not complete cleanly"
    fi
  done
}

main() {
  parse_args "$@"
  detect_os
  assert_supported_linux

  if [ "$SETUP_MODE" = list ]; then list_modules; exit 0; fi

  ensure_dir "$SETUP_STATE_DIR" >/dev/null 2>&1 || true
  mkdir -p "$SETUP_STATE_DIR"

  local f
  for f in $(module_files); do
    # shellcheck disable=SC1090
    . "$f"
  done

  printf '%s%s%s on %s%s %s (%s)%s   profiles: %s%s%s   mode: %s%s%s\n' \
    "$C_BOLD" "setup" "$C_RESET" \
    "$C_CYAN" "$SETUP_OS" "$SETUP_OS_VERSION" "$SETUP_ARCH" "$C_RESET" \
    "$C_CYAN" "$SETUP_PROFILES" "$C_RESET" \
    "$C_CYAN" "$SETUP_MODE" "$C_RESET"
  is_check && printf '%s(dry run - nothing will be written)%s\n' "$C_DIM" "$C_RESET"

  run_modules
  log_summary

  if [ -n "${SETUP_BACKUP_DIR:-}" ] && [ -d "${SETUP_BACKUP_DIR:-/nonexistent}" ]; then
    printf 'backups: %s\n' "$(tilde "$SETUP_BACKUP_DIR")"
  fi

  [ "$SETUP_FAILED" -gt 0 ] && return 1
  # --check exits non-zero when work is pending, so CI can gate on convergence.
  if is_check && [ "$SETUP_CHANGED" -gt 0 ]; then return 2; fi
  return 0
}
