#!/bin/bash
set -euo pipefail

usage() {
  printf '%s\n' 'Usage: run-opencode-podman.sh [--local] [--no-workspace]'
}

bind=0.0.0.0
mount_workspace=1
while (($#)); do
  case "$1" in
    --local) bind=127.0.0.1 ;;
    --no-workspace) mount_workspace=0 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
  shift
done

if ((EUID == 0)); then
  echo 'Run as an unprivileged user, not root.' >&2
  exit 1
fi
command -v podman >/dev/null || { echo 'podman is required.' >&2; exit 1; }

workspace=$(pwd -P)
home=$(cd -- "$HOME" && pwd -P)

# Reject broad mounts and sensitive system trees, including symlink aliases.
# Protect the home directory, its ancestors, and hidden home configuration.
safe_workspace() {
  case "$workspace" in
    /|/home|/root|/root/*|/boot|/boot/*|/efi|/efi/*|/dev|/dev/*|/proc|/proc/*|/sys|/sys/*|/etc|/etc/*|/usr|/usr/*|/bin|/bin/*|/sbin|/sbin/*|/lib|/lib/*|/lib32|/lib32/*|/lib64|/lib64/*|/var|/var/*|/run|/run/*|/tmp|/var/tmp|/mnt|/media|/srv|/opt|/lost+found|/lost+found/*|*:*|"$home"|"$home"/.*)
      return 1 ;;
  esac
  case "$home" in
    "$workspace"/*) return 1 ;;
  esac
  # Never mount another user's entire home, even if it is accessible.
  case "$workspace" in
    /home/*/*) ;;
    /home/*) return 1 ;;
  esac
}

mount_args=()
if ((mount_workspace)) && safe_workspace; then
  mount_args=(-v "$workspace:/workspace:rw")
  printf 'Mounting %s at /workspace\n' "$workspace" >&2
  workspace_key=$(printf '%s' "$workspace" | sha256sum)
  workspace_key=${workspace_key%% *}
else
  echo 'Using an empty container-local /workspace (no host directory mounted).' >&2
  workspace_key=empty
fi

# Do not put the password in the command line or persist it in the repo.
if [[ -z ${OPENCODE_PASSWORD:-} ]]; then
  if [[ ! -t 0 ]]; then
    echo 'Set OPENCODE_PASSWORD for non-interactive launches.' >&2
    exit 1
  fi
  read -rs -p 'OpenCode password: ' OPENCODE_PASSWORD
  printf '\n' >&2
fi
if [[ -z $OPENCODE_PASSWORD ]]; then
  echo 'A nonempty OpenCode password is required.' >&2
  exit 1
fi
export OPENCODE_PASSWORD

tty_args=()
if [[ -t 0 && -t 1 ]]; then
  tty_args=(-it)
fi

exec podman run --rm "${tty_args[@]}" \
  --name opencode-direct \
  --network=pasta:-T,11434 \
  -p "$bind:4096:4096" \
  -e OPENCODE_PASSWORD \
  -v "opencode-data-$workspace_key:/root/.local/share/opencode" \
  "${mount_args[@]}" \
  -w /workspace \
  --entrypoint /bin/sh \
  ghcr.io/anomalyco/opencode:2.4.2 \
  -c '
    set -e
    mkdir -p /root/.config/opencode
    cat > /root/.config/opencode/opencode.json <<EOF
{
  "providers": {
    "ollama": {
      "settings": {
        "baseURL": "http://127.0.0.1:11434/v1"
      }
    }
  },
  "agents": {
    "build": {
      "permissions": [
        {"action": "subagent", "resource": "*", "effect": "deny"}
      ]
    }
  }
}
EOF
    exec opencode serve --hostname 0.0.0.0 --port 4096
  '
