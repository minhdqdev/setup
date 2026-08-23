#!/usr/bin/env bash
# Idempotent primitives.
#
# Every function here is safe to run any number of times: it inspects the current
# state first, reports "ok" when nothing is needed, and only mutates when the
# desired state differs. Under --check nothing is written at all, so a second run
# reporting zero changes is a real proof of convergence (see tests/idempotency.sh).

is_check() { [ "${SETUP_MODE:-apply}" = check ]; }

# ---------------------------------------------------------------- backups ----

# Backups land under one timestamped directory per run, mirroring the absolute
# path, so a bad edit is always recoverable and repeated runs never litter $HOME.
setup_backup_dir() {
  if [ -z "${SETUP_BACKUP_DIR:-}" ]; then
    SETUP_BACKUP_DIR="${SETUP_STATE_DIR}/backups/$(date +%Y%m%d-%H%M%S)"
  fi
  printf '%s' "$SETUP_BACKUP_DIR"
}

backup_file() {
  local file="$1" dir rel
  [ -e "$file" ] || return 0
  is_check && return 0
  dir="$(setup_backup_dir)"
  rel="${file#/}"
  mkdir -p "$dir/$(dirname "$rel")"
  cp -p "$file" "$dir/$rel"
  log_debug "backed up $file -> $dir/$rel"
}

# ------------------------------------------------------------ directories ----

ensure_dir() {
  local dir="$1" mode="${2:-}"
  if [ -d "$dir" ]; then
    log_debug "dir exists: $dir"
    return 0
  fi
  log_changed "create directory $dir"
  is_check && return 0
  mkdir -p "$dir"
  [ -n "$mode" ] && chmod "$mode" "$dir"
  return 0
}

# ------------------------------------------------------------------ files ----

# ensure_file <path> <mode> <<<"content"  — writes only when content differs.
ensure_file() {
  local path="$1" mode="${2:-644}" content
  content="$(cat)"
  if [ -f "$path" ] && [ "$(cat "$path")" = "$content" ]; then
    log_ok "$(tilde "$path") up to date"
    [ -n "$mode" ] && ensure_mode "$path" "$mode"
    return 0
  fi
  log_changed "write $(tilde "$path")"
  is_check && return 0
  backup_file "$path"
  mkdir -p "$(dirname "$path")"
  printf '%s\n' "$content" > "$path.setup-tmp.$$"
  mv -f "$path.setup-tmp.$$" "$path"
  [ -n "$mode" ] && chmod "$mode" "$path"
  return 0
}

ensure_mode() {
  local path="$1" want="$2" cur
  [ -e "$path" ] || return 0
  cur=$(stat_mode "$path")
  [ "$cur" = "$want" ] && return 0
  log_changed "chmod $want $(tilde "$path") (was $cur)"
  is_check && return 0
  chmod "$want" "$path"
}

stat_mode() {
  if [ "$SETUP_OS" = macos ]; then
    stat -f '%OLp' "$1" 2>/dev/null
  else
    stat -c '%a' "$1" 2>/dev/null
  fi
}

# ensure_line <file> <line>  — append the line only when absent.
# This is the fix for the classic `echo >> ~/.bash_profile` bug that duplicated
# the tmux autostart block on every run of the old setup_tmux.sh.
ensure_line() {
  local file="$1" line="$2"
  if [ -f "$file" ] && grep -qxF -- "$line" "$file"; then
    log_ok "$(tilde "$file") already contains: ${line:0:48}"
    return 0
  fi
  log_changed "append to $(tilde "$file"): ${line:0:48}"
  is_check && return 0
  backup_file "$file"
  mkdir -p "$(dirname "$file")"
  # Guarantee the existing file ends with a newline before appending.
  if [ -s "$file" ] && [ -n "$(tail -c1 "$file")" ]; then printf '\n' >> "$file"; fi
  printf '%s\n' "$line" >> "$file"
}

# ensure_block <file> <name> [comment-char] <<<"content"
#
# Maintains a delimited region that we own completely. Content between the
# markers is replaced wholesale; everything else in the file is left untouched.
# That lets us manage ~/.zshrc without ever clobbering the user's own lines.
ensure_block() {
  local file="$1" name="$2" cc="${3:-#}" content begin end desired current
  content="$(cat)"
  begin="$cc >>> setup:$name >>> managed block - edits here are overwritten"
  end="$cc <<< setup:$name <<<"
  desired="$(printf '%s\n%s\n%s' "$begin" "$content" "$end")"

  if [ -f "$file" ] && grep -qxF -- "$begin" "$file"; then
    current="$(awk -v b="$begin" -v e="$end" '
      $0 == b {inb = 1} inb {print} $0 == e {inb = 0}
    ' "$file")"
    if [ "$current" = "$desired" ]; then
      log_ok "$(tilde "$file") block '$name' up to date"
      return 0
    fi
    log_changed "update block '$name' in $(tilde "$file")"
    is_check && return 0
    backup_file "$file"
    awk -v b="$begin" -v e="$end" -v repl="$desired" '
      $0 == b {print repl; skip = 1; next}
      $0 == e {skip = 0; next}
      !skip   {print}
    ' "$file" > "$file.setup-tmp.$$"
    mv -f "$file.setup-tmp.$$" "$file"
    return 0
  fi

  log_changed "add block '$name' to $(tilde "$file")"
  is_check && return 0
  backup_file "$file"
  mkdir -p "$(dirname "$file")"
  if [ -s "$file" ] && [ -n "$(tail -c1 "$file")" ]; then printf '\n' >> "$file"; fi
  printf '\n%s\n' "$desired" >> "$file"
}

# remove_block <file> <name> [comment-char] — clean uninstall of a managed block.
remove_block() {
  local file="$1" name="$2" cc="${3:-#}" begin end
  begin="$cc >>> setup:$name >>> managed block - edits here are overwritten"
  end="$cc <<< setup:$name <<<"
  [ -f "$file" ] || return 0
  grep -qxF -- "$begin" "$file" || { log_ok "no block '$name' in $(tilde "$file")"; return 0; }
  log_changed "remove block '$name' from $(tilde "$file")"
  is_check && return 0
  backup_file "$file"
  awk -v b="$begin" -v e="$end" '
    $0 == b {skip = 1; next} $0 == e {skip = 0; next} !skip {print}
  ' "$file" > "$file.setup-tmp.$$"
  mv -f "$file.setup-tmp.$$" "$file"
}

# ---------------------------------------------------------------- symlinks ---

ensure_symlink() {
  local target="$1" link="$2" cur
  if [ -L "$link" ]; then
    cur="$(readlink "$link")"
    if [ "$cur" = "$target" ]; then
      log_ok "$(tilde "$link") -> $(tilde "$target")"
      return 0
    fi
    log_changed "relink $(tilde "$link") -> $(tilde "$target") (was $cur)"
    is_check && return 0
    rm -f "$link"
  elif [ -e "$link" ]; then
    # A real file is in the way. Preserve it rather than deleting the user's data.
    log_changed "replace $(tilde "$link") with symlink (existing file backed up)"
    is_check && return 0
    backup_file "$link"
    rm -rf "$link"
  else
    log_changed "link $(tilde "$link") -> $(tilde "$target")"
    is_check && return 0
  fi
  mkdir -p "$(dirname "$link")"
  ln -s "$target" "$link"
}

# ------------------------------------------------------------------ misc -----

# Print a path with $HOME collapsed to ~ for readable output.
tilde() { printf '%s' "${1/#$HOME/\~}"; }

# Run a command, honouring --check. Usage: run_cmd "description" cmd args...
#
# Output is captured rather than discarded: a silently swallowed failure is worse
# than a noisy one, because the next --check reports the work as still pending
# with no clue as to why.
run_cmd() {
  local desc="$1"; shift
  log_changed "$desc"
  is_check && return 0

  local rc=0 out=""
  if [ "${SETUP_VERBOSE:-0}" = 1 ]; then
    "$@" || rc=$?
  else
    out="$("$@" 2>&1)" || rc=$?
  fi

  if [ "$rc" -ne 0 ]; then
    log_fail "$desc (exit $rc)"
    if [ -n "$out" ]; then
      printf '%s\n' "$out" | tail -8 | while IFS= read -r _line; do
        printf '      %s%s%s\n' "$C_DIM" "$_line" "$C_RESET" >&2
      done
    fi
    return "$rc"
  fi
  return 0
}
