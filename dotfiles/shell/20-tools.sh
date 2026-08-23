# shellcheck shell=sh
# Tool activation hooks. Each is guarded so a machine missing the tool still
# gets a clean shell rather than a "command not found" on every prompt.

# Homebrew: sets PATH, MANPATH and HOMEBREW_PREFIX.
#
# `brew shellenv` prepends unconditionally, so running it a second time (an rc
# file that already calls it, a nested shell, `exec zsh`) silently duplicates
# entries in PATH. Skip when a previous call already set HOMEBREW_PREFIX.
if [ -z "${HOMEBREW_PREFIX:-}" ]; then
  for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
    if [ -x "$_brew" ]; then eval "$("$_brew" shellenv)"; break; fi
  done
  unset _brew
fi

# mise: single version manager for node, python, go, java, ...
if command -v mise >/dev/null 2>&1; then
  if [ -n "${ZSH_VERSION:-}" ]; then
    eval "$(mise activate zsh)"
  elif [ -n "${BASH_VERSION:-}" ]; then
    eval "$(mise activate bash)"
  fi
fi

# direnv: per-project environment, loaded from .envrc
if command -v direnv >/dev/null 2>&1; then
  if [ -n "${ZSH_VERSION:-}" ]; then
    eval "$(direnv hook zsh)"
  elif [ -n "${BASH_VERSION:-}" ]; then
    eval "$(direnv hook bash)"
  fi
fi

# zoxide: smarter cd
if command -v zoxide >/dev/null 2>&1; then
  if [ -n "${ZSH_VERSION:-}" ]; then
    eval "$(zoxide init zsh)"
  elif [ -n "${BASH_VERSION:-}" ]; then
    eval "$(zoxide init bash)"
  fi
fi

# fzf: key bindings (Ctrl-R history, Ctrl-T files) and completion.
if command -v fzf >/dev/null 2>&1; then
  # fzf >= 0.48 ships its own shell integration; older builds use the files
  # dropped next to the binary by the install script.
  if fzf --zsh >/dev/null 2>&1 && [ -n "${ZSH_VERSION:-}" ]; then
    eval "$(fzf --zsh)"
  elif fzf --bash >/dev/null 2>&1 && [ -n "${BASH_VERSION:-}" ]; then
    eval "$(fzf --bash)"
  fi
  command -v fd >/dev/null 2>&1 && \
    export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
fi
