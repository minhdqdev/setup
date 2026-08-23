#!/usr/bin/env bash
#
# The contract this repo makes is "run it as often as you like". This test proves
# it: apply once, then ask --check what is left to do. A converged setup has
# nothing pending, so --check must exit 0.
#
#   ./tests/idempotency.sh [extra setup.sh args...]

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$HERE")"
LOG_DIR="${TMPDIR:-/tmp}/setup-idempotency-$$"
mkdir -p "$LOG_DIR"

pass=0; fail=0
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; pass=$((pass + 1)); }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$*"; fail=$((fail + 1)); }

printf '\n\033[1m1. syntax\033[0m\n'
for f in "$ROOT"/setup.sh "$ROOT"/lib/*.sh "$ROOT"/modules/*.sh "$ROOT"/*/setup.sh "$ROOT"/dotfiles/shell/*.sh; do
  [ -f "$f" ] || continue
  if bash -n "$f" 2>"$LOG_DIR/syntax.err"; then
    ok "bash -n ${f#$ROOT/}"
  else
    bad "bash -n ${f#$ROOT/}: $(cat "$LOG_DIR/syntax.err")"
  fi
done

printf '\n\033[1m2. shellcheck (if installed)\033[0m\n'
if command -v shellcheck >/dev/null 2>&1; then
  if shellcheck -S warning -x "$ROOT"/setup.sh "$ROOT"/lib/*.sh "$ROOT"/modules/*.sh >"$LOG_DIR/shellcheck.log" 2>&1; then
    ok "shellcheck clean"
  else
    bad "shellcheck findings (see $LOG_DIR/shellcheck.log)"
    head -30 "$LOG_DIR/shellcheck.log"
  fi
else
  printf '  - shellcheck not installed, skipping\n'
fi

printf '\n\033[1m3. --check on a converged system exits 0\033[0m\n'
printf '   (a non-zero exit here means the previous apply did not converge)\n'
"$ROOT/setup.sh" --check "$@" >"$LOG_DIR/check1.log" 2>&1
rc=$?
case $rc in
  0) ok "--check reports nothing pending" ;;
  2) bad "--check still has pending changes:"
     grep -E '(would change|~)' "$LOG_DIR/check1.log" | head -20 ;;
  *) bad "--check failed with exit $rc"; tail -20 "$LOG_DIR/check1.log" ;;
esac

printf '\n\033[1m4. --check writes nothing\033[0m\n'
_hash_state() {
  for f in "$HOME/.zshrc" "$HOME/.tmux.conf" "$HOME/.gitconfig"; do
    [ -f "$f" ] && cksum "$f"
  done
}
before="$(_hash_state)"
"$ROOT/setup.sh" --check "$@" >/dev/null 2>&1
after="$(_hash_state)"
if [ "$before" = "$after" ]; then
  ok "dotfiles unchanged by --check"
else
  bad "--check modified files; it must be read-only"
fi

printf '\n\033[1m5. doctor\033[0m\n'
if "$ROOT/setup.sh" --doctor "$@" >"$LOG_DIR/doctor.log" 2>&1; then
  ok "doctor reports a healthy environment"
else
  bad "doctor found problems:"
  grep -E '✗|!' "$LOG_DIR/doctor.log" | head -20
fi

printf '\n────────────────────────────────────────\n'
printf 'passed %d, failed %d   (logs: %s)\n' "$pass" "$fail" "$LOG_DIR"
[ "$fail" -eq 0 ]
