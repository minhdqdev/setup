#!/usr/bin/env bash
# desc: install every CLI tool in the selected profiles, from packages/manifest.psv

mod_packages_apply() {
  pkg_ensure_profiles "$SETUP_PROFILES"
  _pkg_ubuntu_binary_shims
}

mod_packages_verify() {
  local name cmd spec missing=0
  for name in $(manifest_tools_for_profiles "$SETUP_PROFILES"); do
    spec="$(tool_source_spec "$name")"
    [ "$(tool_source "$spec")" = skip ] && continue
    cmd="$(tool_check_cmd "$name")"
    if have "$cmd"; then
      log_ok "$(printf '%-12s %s' "$name" "$(command -v "$cmd")")"
    else
      log_fail "$(printf '%-12s missing (%s)' "$name" "$spec")"
      missing=$((missing + 1))
    fi
  done
  [ "$missing" -gt 0 ] && return 1
  return 0
}

# Debian renames two binaries to avoid clashes: fd-find ships `fdfind` and bat
# ships `batcat`. Without these shims, tools that shell out to `fd`/`bat`
# (LazyVim's picker among them) silently fall back to slower paths.
_pkg_ubuntu_binary_shims() {
  is_linux || return 0
  _shim_binary fdfind fd
  _shim_binary batcat bat
}

_shim_binary() {
  local real="$1" wanted="$2" target
  have "$wanted" && { log_ok "$wanted available"; return 0; }
  target="$(command -v "$real" 2>/dev/null)" || return 0
  ensure_symlink "$target" "$HOME/.local/bin/$wanted"
}

# ------------------------------------------------------- special installers ---
# Referenced as `special:` in the manifest; the runner calls install_<name>.

install_mise() {
  if have mise; then log_ok "mise $(mise --version 2>/dev/null | head -1)"; return 0; fi
  log_changed "install mise"
  is_check && return 0
  curl -fsSL https://mise.run | MISE_INSTALL_PATH="$HOME/.local/bin/mise" sh \
    || { log_fail "mise install failed"; return 1; }
}

install_uv() {
  if have uv; then log_ok "uv $(uv --version 2>/dev/null)"; return 0; fi
  log_changed "install uv"
  is_check && return 0
  curl -fsSL https://astral.sh/uv/install.sh | sh \
    || { log_fail "uv install failed"; return 1; }
}

install_buildtools() {
  # macOS gets this from the Xcode CLT in the prereqs module.
  have cc && log_ok "C toolchain present" || log_warn "no C toolchain"
  return 0
}

install_kubectl() {
  if have kubectl; then log_ok "kubectl $(kubectl version --client -o json 2>/dev/null | jq -r .clientVersion.gitVersion 2>/dev/null)"; return 0; fi
  _install_apt_repo_kubernetes
  apt_install kubectl
}

install_helm() {
  if have helm; then log_ok "helm $(helm version --short 2>/dev/null)"; return 0; fi
  log_changed "install helm"
  is_check && return 0
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash \
    || { log_fail "helm install failed"; return 1; }
}

install_argocd() {
  if have argocd; then log_ok "argocd $(argocd version --client --short 2>/dev/null | head -1)"; return 0; fi
  log_changed "install argocd CLI"
  is_check && return 0
  local arch=amd64
  [ "$SETUP_ARCH" = arm64 ] && arch=arm64
  local url="https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-${arch}"
  curl -fsSL -o /tmp/argocd-setup "$url" \
    && as_root install -m 555 /tmp/argocd-setup /usr/local/bin/argocd \
    && rm -f /tmp/argocd-setup \
    || { log_fail "argocd install failed"; return 1; }
}

install_docker() {
  if have docker; then log_ok "docker $(docker --version 2>/dev/null)"; return 0; fi
  log_changed "install Docker Engine from the official repository"
  is_check && return 0
  as_root install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | as_root gpg --batch --yes --dearmor -o /etc/apt/keyrings/docker.gpg
  as_root chmod a+r /etc/apt/keyrings/docker.gpg
  local codename; codename="$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")"
  printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu %s stable\n' \
    "$(dpkg --print-architecture)" "$codename" \
    | as_root tee /etc/apt/sources.list.d/docker.list >/dev/null
  _APT_UPDATED=0
  apt_install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  # Let the current user talk to the daemon without sudo.
  if ! id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
    log_changed "add $USER to the docker group (log out and back in to take effect)"
    as_root usermod -aG docker "$USER"
  fi
}

_install_apt_repo_kubernetes() {
  local list=/etc/apt/sources.list.d/kubernetes.list
  [ -f "$list" ] && { log_ok "kubernetes apt repo configured"; return 0; }
  log_changed "add the kubernetes apt repository"
  is_check && return 0
  as_root install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.31/deb/Release.key \
    | as_root gpg --batch --yes --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
  printf 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.31/deb/ /\n' \
    | as_root tee "$list" >/dev/null
  _APT_UPDATED=0
}
