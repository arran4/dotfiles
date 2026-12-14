#!/bin/sh
set -eu

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
root=$(CDPATH='' cd -- "$here/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bin" "$tmp/project" "$tmp/home/.ssh" "$tmp/home/project with spaces" "$tmp/home/project,comma"
export HOME="$tmp/home"
ln -s "$HOME" "$tmp/home-link"

# Fake the container CLI; no daemon, registry, image or credentials are used.
cat > "$tmp/bin/container-mock" <<'MOCK'
#!/bin/sh
set -eu
printf '%s %s\n' "${0##*/}" "$*" >> "$MOCK_LOG"
case "$1:$2" in
  container:exists|container:inspect)
    [ "${MOCK_EXISTING_CONTAINER:-0}" = 1 ]
    exit $? ;;
  image:exists|image:inspect)
    if [ "${3:-}" = '--format' ]; then
      case "${4:-}" in
        *'opencode-server'*) printf '%s\n' "${MOCK_SERVER_LABEL:-1}" ;;
        *) printf '%s\n' "${MOCK_SEED_LABEL:-<no value>}" ;;
      esac
      exit 0
    fi
    if [ "${MOCK_IMAGE_PRESENT:-1}" = 1 ]; then
      exit 0
    fi
    if [ -f "$MOCK_PULLED_IMAGE" ] && [ "$(cat "$MOCK_PULLED_IMAGE")" = "${3:-}" ]; then
      exit 0
    fi
    exit 1 ;;
  inspect:*)
    case "${3:-}" in
      *'dev-entrypoint-mode'*) printf '%s\n' "${MOCK_ENTRYPOINT_MODE:-<no value>}" ;;
      *'.Mounts'*)
        [ "${MOCK_MOUNT_INSPECT_FAIL:-0}" != 1 ] || exit 1
        printf '%s\n' "${MOCK_WORKSPACE_SOURCE:-}" ;;
      *) printf '%s\n' "${MOCK_RUNNING:-false}" ;;
    esac
    exit 0 ;;
  pull:*)
    [ "${MOCK_PULL_FAIL:-0}" != 1 ] || exit 1
    printf '%s\n' "$2" > "$MOCK_PULLED_IMAGE"
    exit 0 ;;
  run:*) printf '%s\n' "$@"; exit 0 ;;
  start:*) exit 0 ;;
esac
printf 'Unexpected container command: %s\n' "$*" >&2
exit 1
MOCK
chmod +x "$tmp/bin/container-mock"
ln -s container-mock "$tmp/bin/podman"
ln -s container-mock "$tmp/bin/docker"
export PATH="$tmp/bin:$PATH"
export MOCK_LOG="$tmp/calls"
export MOCK_PULLED_IMAGE="$tmp/pulled-image"
# The ordinary layout tests run without host /dev/fuse. Nested-mode tests
# separately exercise argument generation and failure on unsupported hosts.
export DEV_PODMAN_SECURITY=off
export DEV_TZ=Australia/Melbourne
cd "$tmp/project"

assert_line() { grep -Fx -- "$1" "$tmp/output" >/dev/null || { echo "Missing argument: $1" >&2; exit 1; }; }
assert_absent() { if grep -Fx -- "$1" "$tmp/output" >/dev/null; then echo "Unexpected argument: $1" >&2; exit 1; fi; }
assert_absent_fragment() { if grep -F -- "$1" "$tmp/output" >/dev/null; then echo "Unexpected output fragment: $1" >&2; exit 1; fi; }
assert_call() { grep -F -- "$1" "$MOCK_LOG" >/dev/null || { echo "Missing call: $1" >&2; exit 1; }; }
assert_no_call() { if grep -F -- "$1" "$MOCK_LOG" >/dev/null; then echo "Unexpected call: $1" >&2; exit 1; fi; }

for engine in podman docker; do
  launcher="$root/home/dot_local/bin/executable_run-dev-${engine}.sh"
  if [ ! -f "$launcher" ]; then
    launcher="$root/dot_local/bin/executable_run-dev-${engine}.sh"
  fi
  sh -n "$launcher"
  rm -f "$MOCK_PULLED_IMAGE"

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_call "$engine pull ghcr.io/arran4/dev-dotfiles-debian:latest"
  assert_line 'ghcr.io/arran4/dev-dotfiles-debian:latest'
  assert_line "type=bind,src=$(pwd -P),dst=/workspace,rw"
  assert_line 'dev-agent-check'
  assert_line 'DEV_HOME_VOLUME_INIT=1'
  assert_line 'DEV_LAUNCHER_COMMAND=run-dev-'"$engine"'.sh'
  assert_line 'DEV_OUTER_ENGINE='"$engine"
  assert_line 'DEV_CONTAINER_NAME=dev-agent-check'
  assert_line 'TZ=Australia/Melbourne'
  assert_line 'DEV_PODMAN_SECURITY=off'
  assert_line 'DEV_DIND=1'
  assert_line 'DEV_DIND_PERSIST=0'
  assert_line 'DEV_CONTAINER_PERSIST=0'
  assert_line 'DEV_CACHE_MODE=ephemeral'
  assert_line 'DEV_CACHE_VOLUME_INIT=1'
  assert_line 'XDG_CACHE_HOME=/home/user/.cache'
  assert_line 'GOCACHE=/home/user/.cache/go-build'
  assert_line 'GOMODCACHE=/home/user/.cache/go-mod'
  assert_line 'npm_config_cache=/home/user/.cache/npm'
  assert_line 'PIP_CACHE_DIR=/home/user/.cache/pip'
  assert_line 'UV_CACHE_DIR=/home/user/.cache/uv'
  assert_line 'YARN_CACHE_FOLDER=/home/user/.cache/yarn'
  assert_line 'PUB_CACHE=/home/user/.cache/pub'
  assert_line 'COREPACK_HOME=/home/user/.cache/corepack'
  if [ "$engine" = podman ]; then
    # Podman's --mount driver option, not Docker's --mount syntax or a
    # malformed two-field -v mount that treats nocopy as the destination.
    assert_line 'type=volume,dst=/home/user/.cache,volume-opt=nocopy='
    assert_absent '/home/user/.cache:nocopy'
    assert_absent 'type=volume,dst=/home/user/.cache,volume-nocopy'
  else
    assert_line 'type=volume,dst=/home/user/.cache,volume-nocopy'
  fi
  assert_line '--rm'
  assert_absent '--restart=no'
  assert_line 'type=volume,src=dev-agent-check-project-home,dst=/home/user'
  assert_absent 'type=volume,src=dev-agent-check-gh,dst=/home/user/.config/gh'
  assert_line '--privileged'
  assert_absent '--device'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_CONTAINER_PERSIST=1 SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_line 'DEV_CONTAINER_PERSIST=1'
  assert_line 'DEV_CACHE_MODE=persistent'
  assert_absent 'DEV_CACHE_VOLUME_INIT=1'
  assert_absent 'GOCACHE=/home/user/.cache/go-build'
  assert_absent '/home/user/.cache:nocopy'
  assert_absent 'type=volume,dst=/home/user/.cache,volume-opt=nocopy='
  assert_absent 'type=volume,dst=/home/user/.cache,volume-nocopy'
  assert_line '--restart=no'
  assert_absent '--rm'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_TZ=Pacific/Auckland TZ=Etc/UTC SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_line 'TZ=Pacific/Auckland'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_TZ='' TZ=Europe/London SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_line 'TZ=Europe/London'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_PULL_MODE=missing SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_no_call "$engine pull "

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_PULL_MODE=never SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_no_call "$engine pull "

  : > "$MOCK_LOG"
  if SANDBOX_NAME=check "$launcher" > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected unseeded published image rejection' >&2; exit 1
  fi
  grep -F 'has no versioned home seed' "$tmp/error" >/dev/null
  assert_no_call "$engine run "

  : > "$MOCK_LOG"
  if MOCK_EXISTING_CONTAINER=1 MOCK_SEED_LABEL=1 SANDBOX_NAME=check "$launcher" > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected disposable mode to refuse an existing stopped container' >&2; exit 1
  fi
  grep -F 'Stopped container dev-agent-check exists from a persistent session' "$tmp/error" >/dev/null
  assert_no_call "$engine start "
  assert_no_call "$engine pull "
  assert_no_call "$engine run "

  : > "$MOCK_LOG"
  MOCK_EXISTING_CONTAINER=1 DEV_CONTAINER_PERSIST=1 SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_call "$engine start -ai"
  assert_no_call "$engine pull "
  assert_no_call "$engine run "

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 SANDBOX_NAME=check DEV_IMAGE=dev-dotfiles-local:dev "$launcher" > "$tmp/output"
  assert_no_call "$engine pull "
  assert_line 'dev-dotfiles-local:dev'
  assert_line 'dev-agent-check'
  assert_line 'DEV_HOME_VOLUME_INIT=1'
  assert_line 'type=volume,src=dev-agent-check-project-home,dst=/home/user'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_HOME_MODE=container SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_line 'DEV_HOME_VOLUME_INIT=1'
  assert_absent 'type=volume,src=dev-agent-check-project-home,dst=/home/user'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_WORKSPACE_MODE=volume SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_line 'type=volume,src=dev-agent-check-workspace,dst=/workspace'
  assert_line 'DEV_VOLUME_INIT=1'

  : > "$MOCK_LOG"
  rm -f "$MOCK_PULLED_IMAGE"
  MOCK_SEED_LABEL=1 MOCK_IMAGE_PRESENT=0 SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_call "$engine pull ghcr.io/arran4/dev-dotfiles-debian:latest"
  assert_line 'type=volume,src=dev-agent-check-project-home,dst=/home/user'

  : > "$MOCK_LOG"
  if MOCK_IMAGE_PRESENT=0 MOCK_PULL_FAIL=1 SANDBOX_NAME=check "$launcher" > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected published-image pull failure' >&2; exit 1
  fi
  assert_call "$engine pull ghcr.io/arran4/dev-dotfiles-debian:latest"
  grep -F 'Could not pull development image' "$tmp/error" >/dev/null
  assert_no_call "$engine run "

  : > "$MOCK_LOG"
  if MOCK_IMAGE_PRESENT=0 DEV_IMAGE=dev-dotfiles-local:dev SANDBOX_NAME=check "$launcher" > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected unavailable local-image failure' >&2; exit 1
  fi
  grep -F 'Build it from containers/dev-dotfiles-debian/Dockerfile' "$tmp/error" >/dev/null
  assert_no_call "$engine pull "

  : > "$MOCK_LOG"
  rm -f "$MOCK_PULLED_IMAGE"
  if MOCK_IMAGE_PRESENT=0 DEV_PULL_MODE=never SANDBOX_NAME=check "$launcher" > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected DEV_PULL_MODE=never to reject missing image' >&2; exit 1
  fi
  assert_no_call "$engine pull "
  assert_no_call "$engine run "

  : > "$MOCK_LOG"
  if DEV_IMAGE=dev-dotfiles-local:dev SANDBOX_NAME=check "$launcher" > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected unseeded custom image to be rejected' >&2; exit 1
  fi
  grep -F 'has no versioned home seed' "$tmp/error" >/dev/null
  assert_no_call "$engine run "

  # Protected physical directories must never become workspace bind mounts.
  for unsafe in / /home /etc /usr /var /tmp "$HOME" "$tmp" "$HOME/.ssh" "$tmp/home-link" "$HOME/project,comma"; do
    : > "$MOCK_LOG"
    (cd "$unsafe"; MOCK_SEED_LABEL=1 SANDBOX_NAME=check "$launcher") > "$tmp/output" 2> "$tmp/error"
    assert_absent_fragment 'dst=/workspace'
    grep -F 'Skipping unsafe workspace bind mount' "$tmp/error" >/dev/null
  done
  (cd "$HOME/project with spaces"; MOCK_SEED_LABEL=1 "$launcher") > "$tmp/output"
  assert_line "type=bind,src=$HOME/project with spaces,dst=/workspace,rw"
  (cd "$HOME"; MOCK_SEED_LABEL=1 SANDBOX_NAME=check DEV_WORKSPACE_MODE=volume "$launcher") > "$tmp/output"
  assert_line 'type=volume,src=dev-agent-check-workspace,dst=/workspace'

  # A retained container's original workspace bind must not bypass the guard.
  : > "$MOCK_LOG"
  MOCK_EXISTING_CONTAINER=1 MOCK_WORKSPACE_SOURCE="$(pwd -P)" SANDBOX_NAME=check "$launcher" --persist-container > "$tmp/output"
  assert_call "$engine start -ai"
  for source in / "$HOME" /etc "$tmp/other-project"; do
    : > "$MOCK_LOG"
    if MOCK_EXISTING_CONTAINER=1 MOCK_WORKSPACE_SOURCE="$source" SANDBOX_NAME=check "$launcher" --persist-container > "$tmp/output" 2> "$tmp/error"; then
      echo 'Expected existing unexpected workspace mount rejection' >&2; exit 1
    fi
    assert_no_call "$engine start "
    grep -F 'refusing to resume' "$tmp/error" >/dev/null
  done
  : > "$MOCK_LOG"
  if MOCK_EXISTING_CONTAINER=1 MOCK_WORKSPACE_SOURCE="$(pwd -P)" SANDBOX_NAME=check "$launcher" --persist-container --no-workspace-mount > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected no-workspace mode to refuse an existing bind mount' >&2; exit 1
  fi
  assert_no_call "$engine start "
  : > "$MOCK_LOG"
  if MOCK_EXISTING_CONTAINER=1 MOCK_MOUNT_INSPECT_FAIL=1 SANDBOX_NAME=check "$launcher" --persist-container > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected mount inspection failure to refuse resume' >&2; exit 1
  fi
  assert_no_call "$engine start "

  : > "$MOCK_LOG"
  if MOCK_SEED_LABEL=1 MOCK_SERVER_LABEL=0 SANDBOX_NAME=check "$launcher" --opencode > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected old image to refuse server mode' >&2; exit 1
  fi
  assert_no_call "$engine run "
  # OpenCode shares the existing project home and private daemon setup.
  MOCK_SEED_LABEL=1 SANDBOX_NAME=check "$launcher" --opencode --gpu > "$tmp/output"
  assert_line 'DEV_ENTRYPOINT_MODE=opencode'
  assert_line '0.0.0.0:4096:4096'
  assert_absent '-it'
  assert_line 'DEV_DIND=1'
  assert_absent 'OPENCODE_PASSWORD'
  if [ "$engine" = podman ]; then
    assert_line '--network=pasta:-T,11434'
    assert_line 'DEV_OLLAMA_BASE_URL=http://127.0.0.1:11434/v1'
    assert_line 'nvidia.com/gpu=all'
  else
    assert_line 'DEV_OLLAMA_BASE_URL=http://host.docker.internal:11434/v1'
    assert_line 'host.docker.internal:host-gateway'
    assert_line '--gpus'
    assert_line 'all'
  fi
  MOCK_SEED_LABEL=1 SANDBOX_NAME=check OPENCODE_PASSWORD='' "$launcher" --opencode > "$tmp/output"
  assert_absent 'OPENCODE_PASSWORD'
  MOCK_SEED_LABEL=1 SANDBOX_NAME=check OPENCODE_PASSWORD=test-only DEV_OPENCODE_BIND=127.0.0.1 DEV_OLLAMA_BASE_URL=http://example.invalid:11434/v1 "$launcher" --opencode > "$tmp/output"
  assert_line '127.0.0.1:4096:4096'
  assert_line 'OPENCODE_PASSWORD'
  assert_line 'DEV_OLLAMA_BASE_URL=http://example.invalid:11434/v1'
  assert_absent_fragment 'test-only'
  assert_absent 'nvidia.com/gpu=all'
  assert_absent '--gpus'
  : > "$MOCK_LOG"
  if MOCK_EXISTING_CONTAINER=1 DEV_CONTAINER_PERSIST=1 SANDBOX_NAME=check "$launcher" --opencode > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected retained shell to refuse server mode' >&2; exit 1
  fi
  assert_no_call "$engine start "
  MOCK_EXISTING_CONTAINER=1 MOCK_ENTRYPOINT_MODE=opencode DEV_CONTAINER_PERSIST=1 SANDBOX_NAME=check "$launcher" --opencode > "$tmp/output"
  assert_call "$engine start -a"
  assert_no_call "$engine start -ai"
  MOCK_SEED_LABEL=1 SANDBOX_NAME=check "$launcher" --opencode --local --no-workspace > "$tmp/output"
  assert_line '127.0.0.1:4096:4096'
  assert_absent_fragment 'dst=/workspace'

  # Explicit commands preserve argument boundaries and appear after the image.
  MOCK_SEED_LABEL=1 SANDBOX_NAME=check "$launcher" -- codex resume --last 'two words' '' "\$(literal)" > "$tmp/output"
  assert_line 'DEV_ENTRYPOINT_MODE=command'
  tail -n 8 "$tmp/output" > "$tmp/tail"
  printf '%s\n' 'ghcr.io/arran4/dev-dotfiles-debian:latest' '--' codex resume --last 'two words' '' "\$(literal)" > "$tmp/expected"
  cmp "$tmp/expected" "$tmp/tail"
  : > "$MOCK_LOG"
  if "$launcher" -- > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected missing command rejection' >&2; exit 1
  fi
  if "$launcher" --opencode -- codex > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected conflicting entrypoint rejection' >&2; exit 1
  fi
  if MOCK_EXISTING_CONTAINER=1 "$launcher" --persist-container -- codex > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected retained command replacement rejection' >&2; exit 1
  fi
  assert_no_call "$engine start "
  assert_no_call "$engine run "

  # Default nested security needs a real /dev/fuse host device.
  if [ ! -c /dev/fuse ]; then
    : > "$MOCK_LOG"
    if DEV_PODMAN_SECURITY=nested MOCK_SEED_LABEL=1 "$launcher" > "$tmp/output" 2> "$tmp/error"; then
      echo 'Expected nested Podman mode to reject missing /dev/fuse' >&2; exit 1
    fi
    grep -F 'requires host /dev/fuse' "$tmp/error" >/dev/null
    assert_no_call "$engine run "
  fi

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_PODMAN_SECURITY=privileged DEV_PODMAN_PERSIST=1 "$launcher" > "$tmp/output"
  assert_line '--privileged'
  assert_line 'DEV_PODMAN_VOLUME_INIT=1'
  assert_line 'type=volume,src=dev-agent-project-podman,dst=/var/lib/dev-podman'
  assert_absent 'type=volume,src=dev-agent-project-docker,dst=/var/lib/docker'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_DIND=0 "$launcher" > "$tmp/output"
  assert_line 'DEV_DIND=0'
  assert_absent '--privileged'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_DIND=1 "$launcher" > "$tmp/output"
  assert_line '--privileged'
  assert_line 'DEV_LAUNCHER_COMMAND=run-dev-'"$engine"'.sh'
  assert_line 'DEV_OUTER_ENGINE='"$engine"
  assert_line 'DEV_CONTAINER_NAME=dev-agent-project'
  assert_line 'DEV_DIND=1'
  assert_line 'DEV_DIND_PERSIST=0'
  assert_absent 'type=volume,src=dev-agent-project-docker,dst=/var/lib/docker'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_DIND=1 DEV_DIND_PERSIST=1 "$launcher" > "$tmp/output"
  assert_line '--privileged'
  assert_line 'DEV_DIND=1'
  assert_line 'DEV_DIND_PERSIST=1'
  assert_line 'type=volume,src=dev-agent-project-docker,dst=/var/lib/docker'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_PODMAN_SECURITY=off "$launcher" --podman-security=privileged > "$tmp/output"
  assert_line '--privileged'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 SANDBOX_NAME=check "$launcher" --persist-container --no-home-volume --no-workspace-mount --podman-security=privileged > "$tmp/output"
  assert_line 'DEV_CONTAINER_PERSIST=1'
  assert_line '--restart=no'
  assert_absent '--rm'
  assert_absent 'type=volume,src=dev-agent-check-project-home,dst=/home/user'
  assert_absent_fragment 'dst=/workspace'
  assert_line '--privileged'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_CONTAINER_PERSIST=1 SANDBOX_NAME=check "$launcher" --ephemeral-container > "$tmp/output"
  assert_line 'DEV_CONTAINER_PERSIST=0'
  assert_line 'DEV_CACHE_MODE=ephemeral'
  assert_line 'DEV_CACHE_VOLUME_INIT=1'
  assert_line '--rm'
  assert_absent '--restart=no'

  : > "$MOCK_LOG"
  if DEV_CONTAINER_PERSIST=2 MOCK_SEED_LABEL=1 "$launcher" > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected invalid container persistence mode to be rejected' >&2; exit 1
  fi
  grep -F 'DEV_CONTAINER_PERSIST must be 0 or 1' "$tmp/error" >/dev/null
  assert_no_call "$engine run "

  : > "$MOCK_LOG"
  if "$launcher" --podman-security=invalid > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected invalid Podman security mode to be rejected' >&2; exit 1
  fi
  grep -F 'Podman security must be' "$tmp/error" >/dev/null
  assert_no_call "$engine run "

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_CACHE_MODE=persistent SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_line 'DEV_CACHE_MODE=persistent'
  assert_absent 'DEV_CACHE_VOLUME_INIT=1'
  assert_absent 'GOCACHE=/home/user/.cache/go-build'
  assert_absent '/home/user/.cache:nocopy'
  assert_absent 'type=volume,dst=/home/user/.cache,volume-opt=nocopy='
  assert_absent 'type=volume,dst=/home/user/.cache,volume-nocopy'

  : > "$MOCK_LOG"
  MOCK_SEED_LABEL=1 DEV_CONTAINER_PERSIST=1 DEV_CACHE_MODE=ephemeral SANDBOX_NAME=check "$launcher" > "$tmp/output"
  assert_line 'DEV_CACHE_MODE=ephemeral'
  assert_line 'GOCACHE=/home/user/.cache/go-build'
  assert_line 'DEV_CACHE_VOLUME_INIT=1'

  : > "$MOCK_LOG"
  if MOCK_SEED_LABEL=1 DEV_CACHE_MODE=invalid SANDBOX_NAME=check "$launcher" > "$tmp/output" 2> "$tmp/error"; then
    echo 'Expected invalid cache mode to be rejected' >&2; exit 1
  fi
  grep -F 'DEV_CACHE_MODE must be auto, ephemeral or persistent' "$tmp/error" >/dev/null
  assert_no_call "$engine run "

done
printf 'Development launcher tests passed.\n'
