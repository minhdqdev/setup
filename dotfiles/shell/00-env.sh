# shellcheck shell=sh
# Environment. Sourced by both bash and zsh, so keep it POSIX-compatible.

export EDITOR="nvim"
export VISUAL="nvim"
export PAGER="less"
export LESS="-FRX"

# Locale. Missing locales are the usual cause of mojibake in tmux and less.
: "${LANG:=en_US.UTF-8}"
export LANG
export LC_ALL="${LC_ALL:-$LANG}"

# Deduplicating PATH helper: prepend only if not already present, so re-sourcing
# this file (a new tmux pane, `exec zsh`) never grows PATH without bound.
path_prepend() {
  case ":$PATH:" in
    *":$1:"*) ;;
    *) [ -d "$1" ] && PATH="$1:$PATH" ;;
  esac
}

path_prepend "$HOME/.local/bin"
path_prepend "$HOME/bin"
export PATH
