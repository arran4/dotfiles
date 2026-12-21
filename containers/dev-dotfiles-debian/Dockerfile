# syntax=docker/dockerfile:1.7

ARG DEBIAN_RELEASE=stable
FROM debian:${DEBIAN_RELEASE}-slim

LABEL org.opencontainers.image.description="Debian development container with dotfiles"

ARG USER_NAME=user
ARG USER_UID=1000
ARG USER_GID=1000
ARG CODEX_RELEASE=latest
ARG NODE_MAJOR=26
ARG GO_VERSION=1.27.5
ARG GO_SHA256_AMD64=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91
ARG GO_SHA256_ARM64=6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb
ARG OPENCODE_VERSION=2.6.6
ARG OPENCODE_SHA256_AMD64=66c939505a2f03124afbe472501be419ab12c41458563ae09932c8bc6aa5072e
ARG OPENCODE_SHA256_ARM64=503b9673ef2d38ff0ac9253388b9eb51a239d7d11af2fc8388d9872e0a67bba2
ARG AST_GREP_VERSION=0.51.4
ARG AST_GREP_SHA256_AMD64=d45e3e09868fe7feda84a8d3ea507529c651b5a251e4a39b628a4030180b02e1
ARG AST_GREP_SHA256_ARM64=f69f77886e2facaf1ef953566f2dc50cbdc8a6ee0f491d77bbb213443fc7113b
ARG GLAB_RELEASE=latest
ARG CHEZMOI_RELEASE=latest
ARG CLAUDE_CODE_VERSION=latest
ARG COPILOT_CLI_VERSION=latest
ARG QWEN_CODE_VERSION=latest
ARG PLAYWRIGHT_CLI_VERSION=latest
ARG MINI_SWE_AGENT_VERSION=
ARG YQ_VERSION=
ARG CLI_PROXY_API_VERSION=latest
ARG GOSUBC_VERSION=latest
ARG G2_VERSION=latest
ARG HEADER_VERSION=latest
ARG RNTOCASE_VERSION=latest
ARG TXTAR_REF=main
ARG JUNIE_VERSION=
ARG FLUTTER_CHANNEL=stable
ARG DOTFILES_RELEASE=unknown
ARG DOTFILES_COMMIT=unknown

ENV DEBIAN_FRONTEND=noninteractive \
  TZ=Australia/Melbourne \
  SHELL=/usr/bin/zsh \
  LANG=en_US.UTF-8 \
  LC_ALL=en_US.UTF-8 \
  PLAYWRIGHT_BROWSERS_PATH=/opt/playwright-browsers \
  BUN_RUNTIME_TRANSPILER_CACHE_PATH=0 \
  PATH=/usr/local/go/bin:${PATH}

# Keep the expensive tool installation separate from the dotfiles-dependent
# home seed so changing dotfiles does not reinstall the entire toolchain.
RUN set -euxo pipefail \
  && apt-get update \
  && apt-get install -y --no-install-recommends \
  curl \
  wget \
  ca-certificates \
  gnupg \
  gpg \
  gpg-agent \
  && mkdir -p -m 755 /etc/apt/keyrings \
  && wget -qO- https://cli.github.com/packages/githubcli-archive-keyring.gpg | tee /etc/apt/keyrings/githubcli-archive-keyring.gpg > /dev/null \
  && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | tee /etc/apt/sources.list.d/github-cli.list > /dev/null \
  && curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | bash - \
  && apt-get update \
  && apt-get install -y --no-install-recommends \
  aria2 \
  elinks \
  httpie \
  links2 \
  lynx \
  w3m \
  jq \
  xmlstarlet \
  libxml2-utils \
  gh \
  git \
  git-lfs \
  git-credential-oauth \
  openssh-client \
  sudo \
  bash \
  bash-completion \
  zsh \
  fish \
  vim \
  neovim \
  less \
  bat \
  git-delta \
  kdiff3 \
  coreutils \
  grep \
  sed \
  gawk \
  findutils \
  diffutils \
  file \
  patch \
  rsync \
  moreutils \
  shellcheck \
  shfmt \
  ripgrep \
  fd-find \
  fzf \
  tmux \
  htop \
  btop \
  tree \
  procps \
  psmisc \
  lsof \
  strace \
  time \
  util-linux \
  bsdextrautils \
  build-essential \
  clang \
  clang-format \
  cmake \
  ninja-build \
  gdb \
  lldb \
  pkg-config \
  make \
  autoconf \
  automake \
  libtool \
  libssl-dev \
  sqlite3 \
  libsqlite3-dev \
  libgtk-3-dev \
  libglu1-mesa \
  libgl1 \
  liblzma-dev \
  python3 \
  python3-pip \
  python3-venv \
  pipx \
  default-jdk \
  maven \
  nodejs \
  docker.io \
  docker-cli \
  docker-buildx \
  docker-compose \
  podman \
  uidmap \
  fuse-overlayfs \
  slirp4netns \
  passt \
  crun \
  iptables \
  tar \
  gzip \
  bzip2 \
  zip \
  unzip \
  7zip \
  xz-utils \
  dos2unix \
  gettext-base \
  iproute2 \
  iputils-ping \
  netcat-openbsd \
  socat \
  openssl \
  traceroute \
  bind9-dnsutils \
  uptimed \
  hugo \
  ca-certificates \
  locales \
  tzdata \
  && for tool in curl wget aria2c elinks http https links2 lynx w3m; do command -v "$tool" || exit 1; done \
  && node --version | grep -F "v${NODE_MAJOR}." \
  && command -v podman \
  && podman --version \
  && command -v docker \
  && docker --version \
  && command -v dockerd \
  && dockerd --version \
  && ln -sf /usr/bin/fdfind /usr/local/bin/fd \
  && ln -sf /usr/bin/batcat /usr/local/bin/bat \
  && ( \
    set -eu; \
    release_path="$GLAB_RELEASE"; \
    if [ "$release_path" = latest ]; then release_path=permalink/latest; fi; \
    release=$(curl -fsSL --retry 3 "https://gitlab.com/api/v4/projects/gitlab-org%2Fcli/releases/$release_path"); \
    tag=$(printf '%s' "$release" | jq -er '.tag_name'); \
    asset="glab_${tag#v}_linux_$(dpkg --print-architecture).deb"; \
    url=$(printf '%s' "$release" | jq -er --arg name "$asset" '.assets.links[] | select(.name == $name) | .url'); \
    sums_url=$(printf '%s' "$release" | jq -er '.assets.links[] | select(.name == "checksums.txt") | .url'); \
    tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; \
    curl -fsSL --retry 3 "$url" -o "$tmp/$asset"; \
    curl -fsSL --retry 3 "$sums_url" -o "$tmp/checksums.txt"; \
    (cd "$tmp" && awk -v name="$asset" '$2 == name { print }' checksums.txt > selected.sha256 && test "$(wc -l < selected.sha256)" -eq 1 && sha256sum -c selected.sha256); \
    dpkg -i "$tmp/$asset"; \
    glab --version \
  ) \
  && ( \
    set -eu; \
    arch=$(dpkg --print-architecture); \
    case "$arch" in \
      amd64) digest="$GO_SHA256_AMD64" ;; \
      arm64) digest="$GO_SHA256_ARM64" ;; \
      *) echo 'Go: unsupported architecture' >&2; exit 1 ;; \
    esac; \
    archive=$(mktemp); trap 'rm -f "$archive"' EXIT; \
    curl -fsSL --retry 3 "https://go.dev/dl/go${GO_VERSION}.linux-${arch}.tar.gz" -o "$archive"; \
    printf '%s  %s\n' "$digest" "$archive" | sha256sum -c -; \
    tar -xzf "$archive" -C /usr/local; \
    ln -s /usr/local/go/bin/go /usr/local/bin/go; \
    ln -s /usr/local/go/bin/gofmt /usr/local/bin/gofmt; \
    go version | grep -F "go${GO_VERSION} " \
  ) \
  && sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen \
  && locale-gen \
  && rm -rf /var/lib/apt/lists/* \
  && groupadd --gid "${USER_GID}" "${USER_NAME}" \
  && useradd --uid "${USER_UID}" --gid "${USER_GID}" --create-home --shell /usr/bin/zsh "${USER_NAME}" \
  && mkdir -p /etc/sudoers.d \
  && echo "${USER_NAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USER_NAME} \
  && chmod 0440 /etc/sudoers.d/${USER_NAME} \
  && PIPX_GLOBAL_HOME=/opt/pipx PIPX_GLOBAL_BIN_DIR=/usr/local/bin pipx install --global --pip-args=--no-cache-dir "mini-swe-agent${MINI_SWE_AGENT_VERSION:+==${MINI_SWE_AGENT_VERSION}}" \
  && PIPX_GLOBAL_HOME=/opt/pipx PIPX_GLOBAL_BIN_DIR=/usr/local/bin pipx install --global --pip-args=--no-cache-dir "yq${YQ_VERSION:+==${YQ_VERSION}}" \
  && /opt/pipx/venvs/mini-swe-agent/bin/python -m pip check \
  && /opt/pipx/venvs/yq/bin/python -m pip check \
  && for tool in mini yq xq tomlq; do command -v "$tool" || exit 1; done \
  && curl -fsSL https://chatgpt.com/codex/install.sh \
    | CODEX_HOME=/opt/codex \
      CODEX_INSTALL_DIR=/usr/local/bin \
      CODEX_NON_INTERACTIVE=1 \
      CODEX_RELEASE="${CODEX_RELEASE}" \
      sh \
  && codex --version \
  && ( \
    case "$(dpkg --print-architecture)" in \
      amd64) asset=opencode-linux-x64-baseline.tar.gz; digest="$OPENCODE_SHA256_AMD64" ;; \
      arm64) asset=opencode-linux-arm64.tar.gz; digest="$OPENCODE_SHA256_ARM64" ;; \
      *) echo 'OpenCode: unsupported architecture' >&2; exit 1 ;; \
    esac && \
    tmp="$(mktemp -d)" && \
    trap 'rm -rf "$tmp"' EXIT && \
    curl -fsSL --retry 3 --output "$tmp/$asset" "https://github.com/anomalyco/opencode/releases/download/v${OPENCODE_VERSION}/$asset" && \
    printf '%s  %s\n' "$digest" "$tmp/$asset" | sha256sum -c - && \
    tar -xzf "$tmp/$asset" -C "$tmp" && \
    binary=$(find "$tmp" -type f -name opencode) && \
    install -m 0755 "$binary" /usr/local/bin/opencode && \
    ln -s opencode /usr/local/bin/opencode2 && \
    opencode --version | grep -F "v${OPENCODE_VERSION}" && \
    opencode2 --version \
  ) \
  && npm install -g "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
  && npm install -g "@github/copilot@${COPILOT_CLI_VERSION}" \
  && ln -s "$(command -v copilot)" /usr/local/bin/github-copilot-cli \
  && copilot --version \
  && github-copilot-cli --version \
  && npm install -g "@qwen-code/qwen-code@${QWEN_CODE_VERSION}" \
  && npm install -g "@playwright/cli@${PLAYWRIGHT_CLI_VERSION}" \
  && playwright-cli install-browser --with-deps --only-shell \
  && playwright-cli --help >/dev/null \
  && GOBIN=/usr/local/bin go install "github.com/router-for-me/CLIProxyAPI/v6/cmd/server@${CLI_PROXY_API_VERSION}" \
  && mv /usr/local/bin/server /usr/local/bin/CLIProxyAPI \
  && go version -m /usr/local/bin/CLIProxyAPI \
  && curl -fsLS https://raw.githubusercontent.com/twpayne/chezmoi/master/assets/scripts/install.sh | sh -s -- -b /usr/local/bin -t "${CHEZMOI_RELEASE}" \
  && git clone --depth 1 --branch "${FLUTTER_CHANNEL}" https://github.com/flutter/flutter.git /opt/flutter \
  && chown -R "${USER_UID}:${USER_GID}" /opt/flutter

# ast-grep is not in the base Debian apt repositories. Install the pinned
# upstream CLI release; avoid the deprecated 'sg' alias (util-linux collision).
RUN set -eu; \
  case "$(dpkg --print-architecture)" in \
    amd64) ast_grep_target=x86_64-unknown-linux-gnu; digest="$AST_GREP_SHA256_AMD64" ;; \
    arm64) ast_grep_target=aarch64-unknown-linux-gnu; digest="$AST_GREP_SHA256_ARM64" ;; \
    *) echo 'ast-grep: unsupported architecture' >&2; exit 1 ;; \
  esac; \
  archive="$(mktemp)"; \
  trap 'rm -f "$archive"' EXIT; \
  curl -fsSL --retry 3 --output "$archive" \
    "https://github.com/ast-grep/ast-grep/releases/download/${AST_GREP_VERSION}/app-${ast_grep_target}.zip"; \
  printf '%s  %s\n' "$digest" "$archive" | sha256sum -c -; \
  unzip -p "$archive" ast-grep > /usr/local/bin/ast-grep; \
  chmod 0755 /usr/local/bin/ast-grep; \
  ast-grep --version | grep -F "${AST_GREP_VERSION}"

# Install all development CLIs together using Go's module installer.
# txtar uses 'module txtar', so it must be built inside a local checkout
# until that upstream module path is corrected. Avoid a separate install layer.
COPY --chmod=0755 containers/dev-dotfiles-debian/test-release-clis.sh /usr/local/bin/dev-dotfiles-test-release-clis
RUN set -eu; \
  export GOBIN=/usr/local/bin GOTOOLCHAIN=auto; \
  go install "github.com/arran4/go-subcommand/cmd/gosubc@${GOSUBC_VERSION}"; \
  go install "github.com/arran4/g2/cmd/g2@${G2_VERSION}"; \
  go install "github.com/arran4/header/cmd/header@${HEADER_VERSION}"; \
  go install "github.com/arran4/rntocase/cmd/rntocase@${RNTOCASE_VERSION}"; \
  tmp="$(mktemp -d)"; \
  git clone --depth 1 --branch "${TXTAR_REF}" https://github.com/arran4/txtar.git "$tmp/txtar"; \
  git -C "$tmp/txtar" rev-parse HEAD; \
  (cd "$tmp/txtar" && go install ./cmd/txtar); \
  rm -rf -- "$tmp"; \
  for tool in gosubc g2 header rntocase txtar; do \
    command -v "$tool"; \
    go version -m "/usr/local/bin/$tool"; \
  done; \
  /usr/local/bin/dev-dotfiles-test-release-clis

# Nested rootless Podman needs subordinate IDs that fit inside a typical
# 65536-ID rootless outer namespace, not useradd's default host-sized range.
# The store is deliberately outside home/workspace and is user-owned before
# any optional persistence volume is mounted on it.
RUN set -eu; \
  sed -i "/^${USER_NAME}:/d" /etc/subuid /etc/subgid; \
  printf '%s:10000:32768\n' "$USER_NAME" >> /etc/subuid; \
  printf '%s:10000:32768\n' "$USER_NAME" >> /etc/subgid; \
  install -d -m 0700 -o "$USER_UID" -g "$USER_GID" /var/lib/dev-podman

ENV PATH=/opt/flutter/bin:/home/${USER_NAME}/.local/bin:${PATH} \
  CONTAINERS_STORAGE_CONF=/etc/containers/dev-podman-storage.conf

COPY --chmod=0644 containers/dev-dotfiles-debian/podman-storage.conf /etc/containers/dev-podman-storage.conf
COPY --chown=${USER_UID}:${USER_GID} --from=dotfiles . /tmp/dotfiles
COPY --chmod=0755 containers/dev-dotfiles-debian/cache-volume-init.sh /usr/local/bin/dev-dotfiles-cache-volume-init
COPY --chmod=0755 containers/dev-dotfiles-debian/entrypoint.sh /usr/local/bin/dev-dotfiles-entrypoint
COPY containers/dev-dotfiles-debian/skel/ /usr/local/share/dev-dotfiles-debian/skel/
COPY --chmod=0755 containers/dev-dotfiles-debian/setup-user.sh /usr/local/bin/dev-dotfiles-setup-user
COPY --chmod=0755 containers/dev-dotfiles-debian/test-playwright.sh /usr/local/bin/dev-dotfiles-test-playwright
COPY --chmod=0755 containers/dev-dotfiles-debian/home-volume-seed.sh /usr/local/bin/dev-dotfiles-home-seed
# Image-managed skills: Codex admin path and an independent source for agy home sync.
COPY containers/dev-dotfiles-debian/agent-skills/ /etc/codex/skills/
COPY containers/dev-dotfiles-debian/agent-skills/ /usr/local/share/dev-dotfiles-debian/agent-skills/
COPY --chmod=0755 containers/dev-dotfiles-debian/sync-agent-skills.sh /usr/local/bin/dev-dotfiles-sync-agent-skills

# Prepare the home as the non-root user, then archive and clear it as root in
# the SAME layer. This avoids a temporary full home in an intermediate image
# layer and avoids switching Dockerfile USER/WORKDIR for build-only operations.
RUN set -eu; \
  home=$(getent passwd "$USER_NAME" | cut -d: -f6); \
  test -d "$home"; \
  install -d -m 0755 /usr/local/share/dev-dotfiles-debian; \
  runuser -u "$USER_NAME" -- sh -c 'cd "$HOME" && exec /usr/local/bin/dev-dotfiles-setup-user'; \
  test ! -e "$home/.codex/antigravity-cli"; \
  test ! -L /workspace; \
  install -d -o "$(id -u "$USER_NAME")" -g "$(id -g "$USER_NAME")" /workspace; \
  if [ -d "$home/workspace" ] && [ ! -L "$home/workspace" ] && [ -z "$(ls -A "$home/workspace")" ]; then rmdir "$home/workspace"; fi; \
  if [ ! -e "$home/workspace" ] && [ ! -L "$home/workspace" ]; then ln -s /workspace "$home/workspace"; fi; \
  find /usr/local/share/dev-dotfiles-debian/skel -type f -printf './%P\n' > /tmp/dev-dotfiles-skel-excludes; \
  tar -C "$home" --exclude-from=/tmp/dev-dotfiles-skel-excludes -cf /usr/local/share/dev-dotfiles-debian/home-seed.tar .; \
  rm /tmp/dev-dotfiles-skel-excludes; \
  digest=$(sha256sum /usr/local/share/dev-dotfiles-debian/home-seed.tar | cut -d ' ' -f 1); \
  printf '%s:%s:%s\n' "$DOTFILES_RELEASE" "$DOTFILES_COMMIT" "$digest" > /usr/local/share/dev-dotfiles-debian/home-seed-version; \
  find "$home" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +

ENV DEV_HOME_SEED_ARCHIVE=/usr/local/share/dev-dotfiles-debian/home-seed.tar \
  DEV_HOME_SEED_VERSION_FILE=/usr/local/share/dev-dotfiles-debian/home-seed-version
LABEL io.github.arran4.dev-dotfiles.home-seed="1" \
  io.github.arran4.dev-dotfiles.opencode-server="1"

USER ${USER_NAME}
WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/dev-dotfiles-entrypoint"]
