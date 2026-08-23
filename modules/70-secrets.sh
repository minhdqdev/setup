#!/usr/bin/env bash
# desc: secrets scaffolding outside version control, plus a plaintext-secret scan

SECRETS_DIR="$HOME/.config/setup"
SECRETS_FILE="$SECRETS_DIR/secrets.env"

mod_secrets_apply() {
  ensure_dir "$SECRETS_DIR" 700
  ensure_mode "$SECRETS_DIR" 700

  if [ -f "$SECRETS_FILE" ]; then
    log_ok "$(tilde "$SECRETS_FILE") exists"
  else
    log_changed "create $(tilde "$SECRETS_FILE") from the template"
    if ! is_check; then
      cp "$SETUP_ROOT/dotfiles/secrets.env.example" "$SECRETS_FILE"
    fi
  fi
  [ -f "$SECRETS_FILE" ] && ensure_mode "$SECRETS_FILE" 600

  # A local override file for anything machine-specific that is not a secret.
  if [ ! -f "$SECRETS_DIR/local.sh" ]; then
    log_changed "create $(tilde "$SECRETS_DIR/local.sh")"
    is_check || printf '# Machine-specific shell settings. Not tracked by the setup repo.\n' > "$SECRETS_DIR/local.sh"
  else
    log_ok "$(tilde "$SECRETS_DIR/local.sh") exists"
  fi

  _secrets_scan
}

mod_secrets_verify() {
  local rc=0
  if [ -d "$SECRETS_DIR" ]; then
    log_ok "$(tilde "$SECRETS_DIR") exists (mode $(stat_mode "$SECRETS_DIR"))"
  else
    log_fail "$(tilde "$SECRETS_DIR") missing"; rc=1
  fi
  if [ -f "$SECRETS_FILE" ]; then
    local mode; mode="$(stat_mode "$SECRETS_FILE")"
    if [ "$mode" = 600 ]; then
      log_ok "secrets.env mode 600"
    else
      log_fail "secrets.env is mode $mode, expected 600"; rc=1
    fi
  fi
  _secrets_scan || rc=1
  return $rc
}

# Look for credentials sitting in plaintext in shell rc files. This catches the
# most common way a key ends up in a public repo: written into ~/.zshrc, then
# the whole dotfile committed later.
_secrets_scan() {
  local found=0 f
  local pattern='sk-[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{30,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{50,}|AKIA[0-9A-Z]{16}|eyJhbGciOi[A-Za-z0-9_-]{10,}'

  for f in "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile"; do
    [ -f "$f" ] || continue
    if grep -qE "$pattern" "$f" 2>/dev/null; then
      log_warn "possible plaintext credential in $(tilde "$f")"
      log_warn "    move it to $(tilde "$SECRETS_FILE") (mode 600) and rotate the exposed key"
      found=1
    fi
  done

  # Same check against this repo, so setup can never become the thing that leaks.
  if git -C "$SETUP_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
    if git -C "$SETUP_ROOT" grep -qIE "$pattern" -- . ':!*.example' ':!modules/70-secrets.sh' 2>/dev/null; then
      log_fail "a credential-shaped string is tracked in this repo - do not push"
      git -C "$SETUP_ROOT" grep -nIE "$pattern" -- . ':!*.example' ':!modules/70-secrets.sh' 2>/dev/null \
        | head -5 | while IFS= read -r line; do log_warn "    ${line%%:*}"; done
      found=1
    fi
  fi

  [ "$found" = 0 ] && log_ok "no plaintext credentials found in shell rc files or this repo"
  return 0
}
