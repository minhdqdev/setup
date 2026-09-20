# setup

Everything needed to bring a development machine up from nothing — commands and
CLI tooling, not vendored binaries. One idempotent script, any platform.

```sh
git clone git@github.com:minhdqdev/setup.git ~/Projects/setup
cd ~/Projects/setup

./setup.sh --check      # dry run: show what would change, write nothing
./setup.sh              # apply
./setup.sh --doctor     # verify an existing machine
```

The platform is detected from `uname` plus `/etc/os-release`, so there is one
entry point rather than one per OS. Supported targets are macOS, Ubuntu/Debian
and WSL2; anything else stops with a clear error instead of guessing.

## Idempotency

The point of this repo is that you can run it as often as you like and never
make the machine worse. Every step reads the current state first and only acts
on a real difference:

| Operation | Primitive | Behaviour on a second run |
|---|---|---|
| Append a shell line | `ensure_line` | Skipped; never duplicates |
| Own a config region | `ensure_block` | Content replaced in place, rest of the file untouched |
| Link a dotfile | `ensure_symlink` | Already-correct link left alone; a real file in the way is backed up first |
| Write a file | `ensure_file` | Byte-compared; written only when it differs |
| Install a package | `pkg_ensure_profiles` | Presence-checked, then batched into one apt/brew call |

Two consequences worth relying on:

- **`--check` never writes.** It is safe on any machine, including one this repo
  has never touched.
- **`--check` exits non-zero (2) when work is pending.** After a successful
  apply it must exit 0, which is what `tests/idempotency.sh` asserts. That makes
  convergence a testable property rather than a claim.

Anything that modifies an existing file backs it up first, into a single
timestamped directory per run:

```
~/.local/state/setup/backups/20260823-181500/home/you/.zshrc
```

## Layout

```
setup.sh                 the entry point; detects the platform itself
lib/
  log.sh                 output + the changed/ok/failed counters
  os.sh                  platform detection, sudo pre-flight
  idem.sh                the idempotent primitives above
  pkg.sh                 manifest-driven package installation
  core.sh                argument parsing and module dispatch
modules/                 NN-name.sh, run in numeric order
packages/
  manifest.psv           every tool, its check command, profiles and per-OS source
  runtimes.txt           language versions managed by mise
dotfiles/                the actual configuration this repo installs
tests/idempotency.sh     syntax, lint, convergence and read-only checks
```

## Modules

Run in order; each is independently selectable with `--only` / `--skip`.

| Module | What it does |
|---|---|
| `prereqs` | C toolchain (Xcode CLT / build-essential), Homebrew, base directories |
| `packages` | Installs every tool in the selected profiles from the manifest |
| `shell` | zsh, oh-my-zsh + plugins, a managed block in `~/.zshrc` |
| `git` | Shared config via `[include]`, global gitignore |
| `tmux` | Managed block in `~/.tmux.conf` |
| `ghostty` | Managed block in Ghostty's config file (skipped if not installed) |
| `neovim` | LazyVim bootstrap, shared options, python provider venv |
| `runtimes` | node / python / go through mise (see below) |
| `secrets` | Secret scaffolding outside git, plus a plaintext-credential scan |

## Profiles

Select with `-p/--profile`; the default is `core,dev`.

| Profile | Contents |
|---|---|
| `core` | git, curl, zsh, tmux, jq, ripgrep, fd, bat, fzf, build tools |
| `dev` | neovim, lazygit, tree-sitter, gh, shellcheck, shfmt, direnv, mise, uv |
| `cloud` | kubectl, helm, k9s, argocd, docker, ansible |
| `extra` | eza, zoxide, delta, yq, htop |

```sh
./setup.sh -p core,dev,cloud     # add the kubernetes/homelab stack
./setup.sh -p all                # everything
./setup.sh --only shell,tmux     # just those two modules
```

## Language runtimes

mise is the single version manager — there is deliberately no nvm, pyenv or
gvm here. Versions live in `packages/runtimes.txt`:

```
node@lts
python@3.12
go@latest
```

`mise use --global` is idempotent, so re-running costs nothing once a version is
installed. The module treats a runtime as satisfied only when it is both pinned
in the global config *and* actually installed — checking the pin alone would
skip the download forever for a config entry whose runtime never landed.

Running nvm alongside mise is not harmless: both put a `node` on PATH, so which
one wins depends on shell init order, and global npm packages installed under
one are invisible to the other. `--doctor` therefore flags a leftover `~/.nvm`,
lists the global packages that need reinstalling under mise's node first, and
leaves the removal to you — deleting a runtime behind your back is not something
a setup script should do.

## Adding a tool

Add one row to `packages/manifest.psv`:

```
name | check-command | profiles | linux-source | macos-source
```

Sources are `apt:<pkg>`, `brew:<pkg>`, `cask:<pkg>`, `special:` or `skip:`. The
Linux policy is **apt first, brew only for the gaps** — where apt has no package
at all, or ships one too old to be useful (`fzf`, `lazygit`, `tree-sitter-cli`).

`special:` means the tool needs a real installer; define `install_<name>` in a
module and the runner will call it. See `install_docker` in
`modules/10-packages.sh` for the shape.

## Configuration this repo owns

Config is installed as a **managed block** delimited by markers, not by
overwriting your files:

```sh
# >>> setup:shell >>> managed block - edits here are overwritten
...
# <<< setup:shell <<<
```

Everything outside the markers is yours and is never touched. To take a file
back, delete the block — or call `remove_block` from `lib/idem.sh`.

The blocks are deliberately thin: they source `dotfiles/**` from this repo, so
editing a fragment here changes every machine without re-running anything.

## Secrets

**Nothing secret belongs in this repo.** The `secrets` module creates:

- `~/.config/setup/secrets.env` (mode 600) — exports, sourced by your shell
- `~/.config/setup/local.sh` — machine-specific non-secret settings

Both are outside version control. `dotfiles/secrets.env.example` is the template.

`--doctor` also scans your shell rc files and this repo for credential-shaped
strings (OpenAI, Google, GitHub, AWS keys and JWTs) and fails if it finds one
tracked in git. Prefer pulling values from a real secret manager:

```sh
export OPENAI_API_KEY="$(op read 'op://Private/openai/credential')"
```

## Requirements

- bash — the scripts stay bash 3.2 compatible, which is what stock macOS ships
- `sudo` for system packages on Linux. `--check` and `--doctor` never need it.
  In a non-interactive shell, pre-authorise with `sudo -v` first, otherwise the
  apt steps stop with a clear error rather than silently doing nothing.

## Tests

```sh
./tests/idempotency.sh
```

Checks syntax on every script, runs shellcheck when installed, asserts `--check`
exits 0 on a converged machine, asserts `--check` leaves dotfiles byte-identical,
and runs `--doctor`.
