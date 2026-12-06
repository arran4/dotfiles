#!/bin/sh
set -eu

# Delegate all runtime policy to the development launcher installed alongside us.
launcher_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
exec "$launcher_dir/run-dev-docker.sh" --opencode "$@"
