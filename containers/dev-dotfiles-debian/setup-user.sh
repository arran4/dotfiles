#!/usr/bin/env bash
# Runs during the image build as the non-root image user.
set -euxo pipefail
# Keep the failing command and line visible without inheriting the trap into
# command substitutions (where a single failure would be reported repeatedly).
trap 'printf "setup-user.sh:%s: command failed (exit %s): %s\n" "$LINENO" "$?" "$BASH_COMMAND" >&2' ERR

install_shell_script_url() {
  url=$1
  tmp=$(mktemp)
  unpacked=
  trap 'rm -f "$tmp" "$unpacked"' RETURN

  curl --fail --silent --show-error --location     --retry 3 --retry-delay 1 --retry-all-errors     "$url" -o "$tmp"

  if gzip -t "$tmp" >/dev/null 2>&1; then
    unpacked=$(mktemp)
    gzip -dc "$tmp" > "$unpacked"
    rm -f "$tmp"
    tmp=$unpacked
    unpacked=
  fi

  bash -n "$tmp"
  bash "$tmp"
  rm -f "$tmp"
  trap - RETURN
}

install_shell_script_url https://antigravity.google/cli/install.sh
agy --version

# The endless yes process may exit with SIGPIPE once chezmoi finishes reading.
# Preserve chezmoi's exit status without treating yes's SIGPIPE as a failure.
set +o pipefail
yes "" | sh -c 'chezmoi init --source /tmp/dotfiles --apply --force --no-tty --debug'
set -o pipefail

rm -f "$HOME/.codex/hooks.json"
# Populate only missing default settings; never replace agent-created config.
(umask 077; rsync -r --ignore-existing /usr/local/share/dev-dotfiles-debian/skel/ "$HOME/")
rm -rf /tmp/dotfiles

flutter --version
go version
test -f "$HOME/.playwright/cli.config.json"
/usr/local/bin/dev-dotfiles-test-playwright
/usr/local/bin/dev-dotfiles-test-release-clis
git --version
docker --version
docker buildx version
docker compose version
codex --version
agy --version
/usr/bin/zsh -l -c 'set -e; command -v agy; command -v codex; command -v flutter; command -v docker; command -v dockerd; case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "login PATH is missing $HOME/.local/bin" >&2; exit 1 ;; esac'

curl -fsSL https://junie.jetbrains.com/install.sh | JUNIE_VERSION="${JUNIE_VERSION:-}" bash
junie --version
{
  echo "dev-dotfiles-debian release: ${DOTFILES_RELEASE} (commit ${DOTFILES_COMMIT})"
  echo ""
  echo "Installed AI Agents & Tools:"
  echo "- Codex: $(codex --version 2>/dev/null || echo 'Unknown')"
  echo "- Antigravity: $(agy --version 2>/dev/null || echo 'Unknown')"
  # Do not exit awk early: pip must finish writing to avoid SIGPIPE under pipefail.
  MINI_SWE_VERSION=$(/opt/pipx/venvs/mini-swe-agent/bin/python -m pip show mini-swe-agent 2>/dev/null | awk '/^Version:/ {print $2}')
  echo "- Mini SWE Agent: ${MINI_SWE_VERSION:-Unknown}"
  echo "- OpenCode AI: $(opencode --version 2>/dev/null || echo 'Unknown')"
  echo "- Claude Code: $(claude --version 2>/dev/null || echo 'Unknown')"
  echo "- GitHub Copilot CLI: $(copilot --version 2>/dev/null || echo 'Unknown')"
  echo "- Qwen Code: $(qwen --version 2>/dev/null || echo 'Unknown')"
  echo "- Node.js: $(node --version)"
  echo "- ast-grep: $(ast-grep --version)"
  echo "- chezmoi: $(chezmoi --version)"
  echo "- GitHub CLI: $(gh --version | head -n 1)"
  echo "- GitLab CLI: $(glab --version | head -n 1)"
  echo "- Playwright CLI: $(playwright-cli --version 2>/dev/null || echo 'Unknown')"
  echo "- yq: $(yq --version)"
  echo "- Flutter: $(flutter --version 2>/dev/null | awk 'NR == 1 {print}' || echo 'Unknown')"
  echo "- Go: $(go version 2>/dev/null || echo 'Unknown')"
  echo "- Git: $(git --version 2>/dev/null || echo 'Unknown')"
  echo "- Docker: $(docker --version 2>/dev/null || echo 'Unknown')"
  echo "- Junie: $(junie --version 2>/dev/null || echo 'Unknown')"
} | sudo tee /etc/motd > /dev/null

{
  echo "codex --dangerously-bypass-approvals-and-sandbox"
  echo "agy --dangerously-skip-permissions"
  echo "mini --yolo"
  echo "opencode"
  echo "opencode serve --hostname 127.0.0.1 --port 4096"
  echo "claude --dangerously-skip-permissions"
  echo "copilot"
  echo "qwen --approval-mode yolo"
  echo "junie"
  echo "curl -fsS http://host.docker.internal:11434/v1/models | jq ."
  echo "gh auth login -h github.com -p https --with-token < ~/.config/gh/container-token"
  echo "gh auth login -h github.com -w -p https"
  echo "gh auth login -h github.com -p https"
  echo "gh auth refresh -h github.com"
  echo "glab auth login"
} >> "/home/${USER_NAME}/.bash_history"
cp "/home/${USER_NAME}/.bash_history" "/home/${USER_NAME}/.zsh_history"

/usr/bin/zsh -l -c 'set -e;
  echo "Running smoke tests...";
  command -v codex >/dev/null || { echo "codex missing"; false; };
  command -v agy >/dev/null || { echo "agy missing"; false; };
  command -v opencode >/dev/null || { echo "opencode missing"; false; };
  command -v claude >/dev/null || { echo "claude missing"; false; };
  command -v copilot >/dev/null || { echo "copilot missing"; false; };
  copilot --version >/dev/null || { echo "Copilot version check failed"; false; };
  github-copilot-cli --version >/dev/null || { echo "Copilot compatibility command failed"; false; };
  command -v qwen >/dev/null || { echo "qwen missing"; false; };
  command -v mini >/dev/null || { echo "mini missing"; false; };
  command -v junie >/dev/null || { echo "junie missing"; false; };
  for tool in rg grep sed awk find xargs fd bat jq yq xq tomlq xmlstarlet xmllint shellcheck shfmt sponge patch rsync file tar zip unzip dos2unix envsubst ps pgrep pkill lsof strace ip ss ping nc socat openssl traceroute git-lfs gosubc g2 header rntocase; do
    command -v "$tool" >/dev/null || { echo "$tool missing"; false; };
  done;
  command -v less >/dev/null || { echo "less missing"; false; };
  command -v delta >/dev/null || { echo "delta missing"; false; };
  command -v nvim >/dev/null || { echo "nvim missing"; false; };
  command -v fish >/dev/null || { echo "fish missing"; false; };
  command -v btop >/dev/null || { echo "btop missing"; false; };
  command -v mvn >/dev/null || { echo "mvn missing"; false; };
  command -v dig >/dev/null || { echo "dig missing"; false; };
  command -v 7z >/dev/null || { echo "7z missing"; false; };
  command -v uprecords >/dev/null || { echo "uprecords missing"; false; };
  command -v git-credential-oauth >/dev/null || { echo "git-credential-oauth missing"; false; };
  command -v docker >/dev/null || { echo "docker missing"; false; };
  command -v dockerd >/dev/null || { echo "dockerd missing"; false; };
  docker buildx version >/dev/null || { echo "docker buildx unavailable"; false; };
  docker compose version >/dev/null || { echo "docker compose unavailable"; false; };
  /opt/pipx/venvs/mini-swe-agent/bin/python -m pip show mini-swe-agent >/dev/null || { echo "mini-swe-agent version check failed"; false; };
  opencode --version >/dev/null || { echo "opencode version check failed"; false; };
  opencode serve --help >/dev/null || { echo "opencode serve unavailable"; false; };
  case "$(claude --help 2>&1)" in *--dangerously-skip-permissions*) ;; *) echo "claude sandbox launch flag unavailable"; false;; esac;
  case "$(qwen --help 2>&1)" in *--approval-mode*) ;; *) echo "qwen approval mode unavailable"; false;; esac;
  test "${LESS:-}" = "-R" || { echo "LESS is not configured for ANSI passthrough"; false; };
  pager="$(git config --global --get core.pager)";
  delta_path="$(command -v delta)";
  test "$(readlink -f "$pager")" = "$(readlink -f "$delta_path")" || { echo "git core.pager is not delta: $pager != $delta_path"; false; };
  git config --global --get-all credential.helper | grep -Eq "oauth( -device)?$" || { echo "git credential helper is not using OAuth"; false; };
  for history_file in ~/.bash_history ~/.zsh_history; do
    grep -Fqx "codex --dangerously-bypass-approvals-and-sandbox" "$history_file" || { echo "codex sandbox command missing from $history_file"; false; };
    grep -Fqx "opencode serve --hostname 127.0.0.1 --port 4096" "$history_file" || { echo "opencode sandbox command missing from $history_file"; false; };
    grep -Fqx "claude --dangerously-skip-permissions" "$history_file" || { echo "claude sandbox command missing from $history_file"; false; };
    grep -Fqx "qwen --approval-mode yolo" "$history_file" || { echo "qwen approval mode command missing from $history_file"; false; };
    grep -Fqx "junie" "$history_file" || { echo "Junie command missing from $history_file"; false; };
    grep -Fqx "curl -fsS http://host.docker.internal:11434/v1/models | jq ." "$history_file" || { echo "Ollama check missing from $history_file"; false; };
    grep -Fqx "gh auth login -h github.com -p https --with-token < ~/.config/gh/container-token" "$history_file" || { echo "GitHub token auth command missing from $history_file"; false; };
    grep -Fqx "gh auth login -h github.com -w -p https" "$history_file" || { echo "GitHub web auth command missing from $history_file"; false; };
    grep -Fqx "gh auth login -h github.com -p https" "$history_file" || { echo "GitHub manual auth command missing from $history_file"; false; };
    grep -Fqx "gh auth refresh -h github.com" "$history_file" || { echo "GitHub auth refresh command missing from $history_file"; false; };
    grep -Fqx "glab auth login" "$history_file" || { echo "GitLab auth command missing from $history_file"; false; };
  done;
  echo "Smoke tests passed."'

# The image build has no credentials, but authentication failures can have
# different diagnostic wording (for example when the API is unavailable).
# Assert observable behaviour rather than matching one obsolete help sentence.
entry_output=$(/usr/local/bin/dev-dotfiles-entrypoint -c "echo 'Entrypoint ran'" 2>&1)
if ! grep -Fq "Checking GitHub CLI authentication status..." <<< "$entry_output"; then
  echo "Entrypoint failed to run auth status check"
  echo "$entry_output"
  exit 1
fi
if ! grep -Fq "Not authenticated with GitHub CLI." <<< "$entry_output" &&
   ! grep -Fq "GitHub CLI could not verify authentication" <<< "$entry_output"; then
  echo "Entrypoint did not provide unauthenticated GitHub CLI guidance"
  echo "$entry_output"
  exit 1
fi
if ! grep -Fq "Per-container token:" <<< "$entry_output" ||
   ! grep -Fq "Web/device OAuth:" <<< "$entry_output"; then
  echo "Entrypoint did not advertise both GitHub authentication modes"
  echo "$entry_output"
  exit 1
fi
if ! grep -Fxq "Entrypoint ran" <<< "$entry_output"; then
  echo "Entrypoint did not continue after auth status check"
  echo "$entry_output"
  exit 1
fi
