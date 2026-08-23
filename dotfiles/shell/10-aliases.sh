# shellcheck shell=sh
# Aliases.

alias vi="nvim"
alias vim="nvim"
alias vimdiff="nvim -d"

alias ll="ls -lh"
alias la="ls -lAh"

alias g="git"
alias gs="git status --short --branch"
alias gd="git diff"
alias gl="git log --oneline --graph --decorate -20"

alias k="kubectl"
alias kx="kubectl config use-context"
alias kn="kubectl config set-context --current --namespace"

# Prefer the modern replacements when they are installed, but never break the
# classic commands on a machine where they are not.
command -v eza >/dev/null 2>&1 && alias ls="eza --group-directories-first"
command -v bat >/dev/null 2>&1 && alias cat="bat --plain --paging=never"
