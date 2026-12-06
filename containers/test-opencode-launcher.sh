#!/bin/sh
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bin" "$tmp/project with spaces"
export CAPTURE="$tmp/args"
export OPENCODE_PASSWORD=test-only
export DEV_DIND_PERSIST=1
export PATH="$tmp/bin:$PATH"
for engine in podman docker; do
  wrapper="$root/home/dot_local/bin/executable_run-opencode-$engine.sh"
  sh -n "$wrapper"
  cp "$wrapper" "$tmp/bin/run-opencode-$engine.sh"
  cat > "$tmp/bin/run-dev-$engine.sh" <<'EOF'
#!/bin/sh
set -eu
printf '%s\n' "$(basename "$0")" "$(pwd -P)" "$@" > "$CAPTURE"
[ "$OPENCODE_PASSWORD" = test-only ]
[ "$DEV_DIND_PERSIST" = 1 ]
EOF
  chmod +x "$tmp/bin/run-opencode-$engine.sh" "$tmp/bin/run-dev-$engine.sh"
done
# Mock only the UID check: no container engines or credentials are used.
cat > "$tmp/bin/id" <<'EOF'
#!/bin/sh
[ "$1" = -u ] && printf '%s\n' 1000
EOF
chmod +x "$tmp/bin/id"
cd "$tmp/project with spaces"
for engine in podman docker; do
  run-opencode-$engine.sh --local --gpu --no-workspace --persist-container
  printf '%s\n' "run-dev-$engine.sh" "$(pwd -P)" --opencode --local --gpu --no-workspace --persist-container > "$tmp/expected"
  diff -u "$tmp/expected" "$CAPTURE"
  run-opencode-$engine.sh
  printf '%s\n' "run-dev-$engine.sh" "$(pwd -P)" --opencode > "$tmp/expected"
  diff -u "$tmp/expected" "$CAPTURE"
done
printf '%s\n' 'OpenCode launcher wrapper tests passed.'
