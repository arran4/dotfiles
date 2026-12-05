#!/bin/bash
set -euo pipefail
launcher=$(realpath "$(dirname "$0")/../home/dot_local/bin/executable_run-opencode-podman.sh")
bash -n "$launcher"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home"
mkdir -p "$HOME/project with spaces" "$HOME/.ssh" "$tmp/bin"
ln -s "$HOME" "$tmp/home-link"
export PATH="$tmp/bin:$PATH"
export OPENCODE_PASSWORD=test-only
export CAPTURE="$tmp/args"
cat > "$tmp/bin/podman" <<'EOF'
#!/bin/bash
printf '%s\n' "$@" > "$CAPTURE"
[[ $OPENCODE_PASSWORD == test-only ]]
EOF
chmod +x "$tmp/bin/podman"
run_from() {
  (cd "$1"; shift; bash "$launcher" "$@")
}
assert_no_mount() {
  if grep -Fq ':/workspace:rw' "$CAPTURE"; then
    echo 'Unexpected host workspace mount' >&2
    exit 1
  fi
}
run_from "$HOME/project with spaces"
grep -Fx "$HOME/project with spaces:/workspace:rw" "$CAPTURE"
grep -Fx '0.0.0.0:4096:4096' "$CAPTURE"
grep -Fx -- '--network=pasta:-T,11434' "$CAPTURE"
grep -Fx 'OPENCODE_PASSWORD' "$CAPTURE"
grep -Fx 'ghcr.io/anomalyco/opencode:2.4.2' "$CAPTURE"
grep -Eq '^opencode-data-[0-9a-f]{64}:/root/.local/share/opencode$' "$CAPTURE"
for path in / /etc /usr /var /tmp "$HOME" "$tmp" "$HOME/.ssh" "$tmp/home-link"; do
  run_from "$path"
  assert_no_mount
done
run_from "$HOME/project with spaces" --local --no-workspace
assert_no_mount
grep -Fx '127.0.0.1:4096:4096' "$CAPTURE"
grep -Fx 'opencode-data-empty:/root/.local/share/opencode' "$CAPTURE"
if (unset OPENCODE_PASSWORD; run_from "$HOME/project with spaces" </dev/null); then
  echo 'Expected missing noninteractive password to fail' >&2
  exit 1
fi
