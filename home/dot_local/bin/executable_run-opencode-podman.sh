#!/bin/sh
set -eu

# Delegate all runtime policy to the development launcher installed alongside us.
if [ "$(id -u)" = 0 ]; then
  echo 'Run as an unprivileged user, not root.' >&2
  exit 1
fi
launcher_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
exec "$launcher_dir/run-dev-podman.sh" --opencode "$@"
