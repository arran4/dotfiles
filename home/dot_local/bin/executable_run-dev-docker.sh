#!/bin/sh
set -eu

# One canonical Dockerfile produces the development image. Inspect its actual
# labels after pulling, rather than trusting a potentially stale local tag.
if [ "$(uname -s)" != Linux ]; then
  echo 'This launcher supports Linux only.' >&2
  exit 1
fi
podman_security=${DEV_PODMAN_SECURITY:-nested}
container_persist=${DEV_CONTAINER_PERSIST:-0}
workspace_mode=${DEV_WORKSPACE_MODE:-bind}
home_mode=${DEV_HOME_MODE:-volume}
cache_mode=${DEV_CACHE_MODE:-auto}
entrypoint_mode=shell
gpu=${DEV_GPU:-off}
opencode_bind=${DEV_OPENCODE_BIND:-0.0.0.0}
ollama_url=${DEV_OLLAMA_BASE_URL:-http://host.docker.internal:11434/v1}

usage() {
  echo 'Usage: run-dev-docker.sh [--podman-security=nested|unconfined|privileged|off] [--persist-container|--ephemeral-container] [--no-home-volume] [--no-workspace-mount] [--opencode] [--gpu] [--local] [--no-workspace] [-- command [args...]]' >&2
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --podman-security=*) podman_security=${1#*=} ;;
    --persist-container) container_persist=1 ;;
    --ephemeral-container) container_persist=0 ;;
    --no-home-volume) home_mode=container ;;
    --no-workspace-mount|--no-workspace) workspace_mode=container ;;
    --local) opencode_bind=127.0.0.1 ;;
    --opencode) entrypoint_mode=opencode ;;
    --gpu) gpu=all ;;
    --) break ;;
    -h|--help) usage; exit 0 ;;
    *) usage; exit 2 ;;
  esac
  shift
done
# Keep the original command vector in positional parameters until engine
# arguments have been appended. No eval or shell quoting round-trip.
command_arg_count=$#
if [ "$command_arg_count" -gt 0 ]; then
  if [ "$command_arg_count" -lt 2 ] || [ -z "$2" ]; then
    echo 'Missing command after --.' >&2; exit 2
  fi
  if [ "$entrypoint_mode" = opencode ]; then
    echo '--opencode cannot be combined with an explicit command.' >&2; exit 2
  fi
  entrypoint_mode=command
fi
case "$podman_security" in
  nested|unconfined|privileged|off) ;;
  *) echo 'Podman security must be nested, unconfined, privileged or off.' >&2; exit 2 ;;
esac
case "$container_persist" in
  0|1) ;;
  *) echo 'DEV_CONTAINER_PERSIST must be 0 or 1.' >&2; exit 2 ;;
esac
case "$cache_mode" in
  auto)
    if [ "$container_persist" = 1 ]; then cache_mode=persistent; else cache_mode=ephemeral; fi ;;
  ephemeral|persistent) ;;
  *) echo 'DEV_CACHE_MODE must be auto, ephemeral or persistent.' >&2; exit 2 ;;
esac
case "$gpu" in off|all) ;; *) echo 'DEV_GPU must be off or all.' >&2; exit 2 ;; esac
case "$opencode_bind" in 127.0.0.1|0.0.0.0) ;; *) echo 'DEV_OPENCODE_BIND must be 127.0.0.1 or 0.0.0.0.' >&2; exit 2 ;; esac
command -v docker >/dev/null 2>&1 || { echo 'docker is required.' >&2; exit 1; }

detect_host_timezone() {
  if [ -n "${DEV_TZ:-}" ]; then
    printf '%s\n' "$DEV_TZ"
    return
  fi
  if [ -n "${TZ:-}" ]; then
    printf '%s\n' "$TZ"
    return
  fi
  if [ -r /etc/timezone ]; then
    timezone=$(head -n 1 /etc/timezone 2>/dev/null || true)
    if [ -n "$timezone" ]; then
      printf '%s\n' "$timezone"
      return
    fi
  fi
  if [ -L /etc/localtime ]; then
    localtime=$(readlink -f /etc/localtime 2>/dev/null || true)
    case "$localtime" in
      /usr/share/zoneinfo/*)
        printf '%s\n' "${localtime#/usr/share/zoneinfo/}"
        return
        ;;
    esac
  fi
  printf '%s\n' 'Australia/Melbourne'
}
container_tz=$(detect_host_timezone)

workspace=$(pwd -P)

# Match the OpenCode launcher: avoid broad or sensitive host mounts.
# Physical paths prevent symlink aliases from bypassing the checks.
safe_workspace() {
  home=$(CDPATH='' cd -- "$HOME" && pwd -P) || return 1
  case "$workspace" in
    /|/home|/root|/root/*|/boot|/boot/*|/efi|/efi/*|/dev|/dev/*|/proc|/proc/*|/sys|/sys/*|/etc|/etc/*|/usr|/usr/*|/bin|/bin/*|/sbin|/sbin/*|/lib|/lib/*|/lib32|/lib32/*|/lib64|/lib64/*|/var|/var/*|/run|/run/*|/tmp|/mnt|/media|/srv|/opt|/lost+found|/lost+found/*|"$home"|"$home"/.*|*:*|*,*|*\"*|*'
'*)
      return 1 ;;
  esac
  case "$home" in
    "$workspace"/*) return 1 ;;
  esac
  case "$workspace" in
    /home/*/.*) return 1 ;;
    /home/*/*) ;;
    /home/*) return 1 ;;
  esac
  return 0
}

if [ "$workspace_mode" = bind ] && ! safe_workspace; then
  printf 'Skipping unsafe workspace bind mount: %s; using container-local /workspace.\n' "$workspace" >&2
  workspace_mode=container
fi
raw=${SANDBOX_NAME:-$(basename "$workspace")}
name=$(printf '%s' "$raw" | LC_ALL=C tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9-]/-/g' -e 's/-\{2,\}/-/g' -e 's/^-//' -e 's/-$//')
name=${name:-default-project}
image=${DEV_IMAGE:-ghcr.io/arran4/dev-dotfiles-debian:latest}
dind=${DEV_DIND:-1}
dind_persist=${DEV_DIND_PERSIST:-0}
podman_persist=${DEV_PODMAN_PERSIST:-0}
host_gateway=${DEV_DOCKER_HOST_GATEWAY:-0}
pull_mode=${DEV_PULL_MODE:-}

case "$image" in ghcr.io/arran4/dev-dotfiles-debian:*) published=1 ;; *) published=0 ;; esac
case "$workspace_mode" in bind|volume|container) ;; *) echo 'DEV_WORKSPACE_MODE must be bind, volume or container.' >&2; exit 2 ;; esac
case "$home_mode" in volume|container) ;; *) echo 'DEV_HOME_MODE must be volume or container.' >&2; exit 2 ;; esac
case "$dind:$dind_persist" in 0:0|1:0|1:1) ;; *) echo 'DEV_DIND and DEV_DIND_PERSIST must be 0 or 1; persistence requires DEV_DIND=1.' >&2; exit 2 ;; esac
case "$podman_persist" in 0|1) ;; *) echo 'DEV_PODMAN_PERSIST must be 0 or 1.' >&2; exit 2 ;; esac
case "$host_gateway" in 0|1) ;; *) echo 'DEV_DOCKER_HOST_GATEWAY must be 0 or 1.' >&2; exit 2 ;; esac
case "$pull_mode" in
  '') if [ "$published" = 1 ]; then pull_mode=always; else pull_mode=never; fi ;;
  always|missing|never) ;;
  *) echo 'DEV_PULL_MODE must be always, missing or never.' >&2; exit 2 ;;
esac

# New containers are disposable by default. Existing stopped containers may
# contain writable-layer state from the previous retained-container default, so
# never delete them implicitly. Persistence is an explicit opt-in.
handle_existing_container() {
  container=$1
  if docker container inspect "$container" >/dev/null 2>&1; then
    if [ "$(docker inspect --format '{{.State.Running}}' "$container")" = true ]; then
      echo "Container $container is already running; use docker exec -it $container zsh to open another shell." >&2
      exit 1
    fi
    if [ "$container_persist" = 1 ]; then
      if [ "$entrypoint_mode" = command ]; then
        echo 'Cannot replace the command of a retained container; use a separate engine exec or recreate explicitly.' >&2; exit 1
      fi
      if ! old_mode=$(docker inspect --format '{{index .Config.Labels "io.github.arran4.dev-entrypoint-mode"}}' "$container"); then
        echo "Cannot verify existing entrypoint mode for $container." >&2; exit 1
      fi
      case "$old_mode" in ''|'<no value>') old_mode=shell ;; esac
      if [ "$old_mode" != "$entrypoint_mode" ]; then
        echo "Existing container uses a different entrypoint mode; recreate it without deleting named volumes." >&2; exit 1
      fi
      if ! existing_workspace=$(docker inspect --format '{{range .Mounts}}{{if and (eq .Type "bind") (eq .Destination "/workspace")}}{{println .Source}}{{end}}{{end}}' "$container"); then
        echo "Cannot verify existing workspace mount for $container; refusing to resume." >&2
        exit 1
      fi
      if [ -n "$existing_workspace" ] && { [ "$workspace_mode" != bind ] || [ "$existing_workspace" != "$workspace" ]; }; then
        echo "Existing workspace bind mount for $container is unsafe or differs from the requested workspace; refusing to resume. Back up writable-layer data and recreate the container without deleting named volumes." >&2
        exit 1
      fi
      echo "Resuming persistent container $container." >&2
      if [ "$entrypoint_mode" = opencode ] && { [ ! -t 0 ] || [ ! -t 1 ]; }; then
        exec docker start -a "$container"
      fi
      exec docker start -ai "$container"
    fi
    echo "Stopped container $container exists from a persistent session. Remove it explicitly without removing named volumes, or rerun with --persist-container (DEV_CONTAINER_PERSIST=1) to resume it." >&2
    exit 1
  fi
}
# Keep canonical container names stable; never replace an existing container.
container="dev-agent-${name}"
handle_existing_container "$container"

if [ "$pull_mode" = always ] || { [ "$pull_mode" = missing ] && ! docker image inspect "$image" >/dev/null 2>&1; }; then
  if ! docker pull "$image"; then
    echo "Could not pull development image $image. Check network access and registry permissions; use DEV_PULL_MODE=missing to permit a cached image. Existing containers and volumes were not changed." >&2
    exit 1
  fi
fi
if ! docker image inspect "$image" >/dev/null 2>&1; then
  echo "Development image $image is missing locally. Build it from containers/dev-dotfiles-debian/Dockerfile, select a published image, or enable registry pulls with DEV_PULL_MODE=always; existing state was not changed." >&2
  exit 1
fi

seed_label=$(docker image inspect --format '{{index .Config.Labels "io.github.arran4.dev-dotfiles.home-seed"}}' "$image")
if [ "$seed_label" != 1 ]; then
  echo "Development image $image has no versioned home seed; use a current image with the seeded-home label." >&2
  exit 1
fi

if [ "$entrypoint_mode" = opencode ]; then
  server_label=$(docker image inspect --format '{{index .Config.Labels "io.github.arran4.dev-dotfiles.opencode-server"}}' "$image")
  if [ "$server_label" != 1 ]; then
    echo "Development image $image does not support OpenCode server mode; pull or build an updated image." >&2
    exit 1
  fi
fi

set -- "$@" run
# OpenCode is a foreground server and can run without a terminal.
if [ "$entrypoint_mode" != opencode ] || { [ -t 0 ] && [ -t 1 ]; }; then
  set -- "$@" -it
fi
set -- "$@" --name "$container"
if [ "$container_persist" = 1 ]; then
  set -- "$@" --restart=no
else
  set -- "$@" --rm
fi
set -- "$@" \
  --hostname "agent-sandbox-${name}" --workdir /workspace \
  --env DEV_LAUNCHER_COMMAND=run-dev-docker.sh \
  --env DEV_OUTER_ENGINE=docker \
  --env DEV_CONTAINER_NAME="$container" \
  --env DEV_CONTAINER_PERSIST="$container_persist" \
  --env DEV_CACHE_MODE="$cache_mode" \
  --env TZ="$container_tz" \
  --env DEV_PODMAN_SECURITY="$podman_security" \
  --env DEV_DIND="$dind" \
  --env DEV_DIND_PERSIST="$dind_persist"

set -- "$@" --env DEV_HOME_VOLUME_INIT=1 \
  --label "io.github.arran4.dev-entrypoint-mode=$entrypoint_mode" \
  --env "DEV_ENTRYPOINT_MODE=$entrypoint_mode" \
  --env "DEV_OLLAMA_BASE_URL=$ollama_url"
if [ "$gpu" = all ]; then
  set -- "$@" --gpus all
fi
if [ "$entrypoint_mode" = opencode ]; then
  set -- "$@" -p "$opencode_bind:4096:4096"
  if [ -n "${OPENCODE_PASSWORD:-}" ]; then
    export OPENCODE_PASSWORD
    set -- "$@" --env OPENCODE_PASSWORD
  fi
  host_gateway=1
  # No host daemon socket or host credentials are implicitly forwarded.
fi
if [ "$home_mode" = volume ]; then
  set -- "$@" --mount "type=volume,src=dev-agent-${name}-project-home,dst=/home/user"
fi

# Ephemeral no-copy cache volumes shadow .cache without changing the named home.
if [ "$cache_mode" = ephemeral ]; then
  set -- "$@" \
    --mount type=volume,dst=/home/user/.cache,volume-nocopy \
    --env DEV_CACHE_VOLUME_INIT=1 \
    --env XDG_CACHE_HOME=/home/user/.cache \
    --env GOCACHE=/home/user/.cache/go-build \
    --env GOMODCACHE=/home/user/.cache/go-mod \
    --env npm_config_cache=/home/user/.cache/npm \
    --env PIP_CACHE_DIR=/home/user/.cache/pip \
    --env UV_CACHE_DIR=/home/user/.cache/uv \
    --env YARN_CACHE_FOLDER=/home/user/.cache/yarn \
    --env PUB_CACHE=/home/user/.cache/pub \
    --env COREPACK_HOME=/home/user/.cache/corepack
fi

case "$workspace_mode" in
  bind) set -- "$@" --mount "type=bind,src=${workspace},dst=/workspace,rw" ;;
  volume) set -- "$@" --env DEV_VOLUME_INIT=1 --mount "type=volume,src=dev-agent-${name}-workspace,dst=/workspace" ;;
  container) ;;
esac
if [ "$host_gateway" = 1 ]; then
  set -- "$@" --add-host host.docker.internal:host-gateway
fi
if [ "$podman_persist" = 1 ]; then
  set -- "$@" --env DEV_PODMAN_VOLUME_INIT=1 \
    --mount "type=volume,src=dev-agent-${name}-podman,dst=/var/lib/dev-podman"
fi
case "$podman_security" in
  nested|unconfined)
    # A private rootless Podman needs nested user namespaces and FUSE overlay.
    # Do not mount host runtime sockets. AppArmor is retained unless explicitly
    # disabled; seccomp and SELinux label separation must allow nesting.
    if [ ! -c /dev/fuse ]; then
      echo 'Nested Podman requires host /dev/fuse. Enable FUSE or use --podman-security=off to launch without nested-Podman support.' >&2
      exit 1
    fi
    set -- "$@" --device /dev/fuse --security-opt seccomp=unconfined --security-opt label=disable
    if [ "$podman_security" = unconfined ]; then
      set -- "$@" --security-opt apparmor=unconfined
    fi ;;
  privileged) set -- "$@" --privileged ;;
  off) ;;
esac
if [ "$dind" = 1 ]; then
  set -- "$@" --privileged
  if [ "$dind_persist" = 1 ]; then
    set -- "$@" --mount "type=volume,src=dev-agent-${name}-docker,dst=/var/lib/docker"
  fi
fi
# Move the original -- and command arguments after the image.
set -- "$@" "$image"
while [ "$command_arg_count" -gt 0 ]; do
  set -- "$@" "docker"
  shift
  command_arg_count=$((command_arg_count - 1))
done
exec docker "$@"
