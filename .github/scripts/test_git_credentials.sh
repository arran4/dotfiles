#!/bin/bash
set -euo pipefail

# Exercise Git's helper resolution with synthetic credentials, offline.
repo="$(cd "$(dirname "$0")/../.." && pwd)"
chezmoi="$(realpath "${1:-$repo/bin/chezmoi}")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/home" "$tmp/source"
touch "$tmp/chezmoi.toml"
export HOME="$tmp/home"
export XDG_CONFIG_HOME="$HOME/.config"
export GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
export GIT_CONFIG_COUNT=0 GIT_ASKPASS=false GIT_PAGER=cat
unset GIT_CONFIG_PARAMETERS
cd "$tmp"

cat > "$tmp/gh" <<'MOCK'
#!/bin/sh
set -eu
test "$*" = 'auth git-credential get'
cat >/dev/null
printf 'username=fixture\npassword=synthetic-test-value\n'
MOCK
chmod +x "$tmp/gh"

render() {
    local headless="$1" oauth="$2" libsecret="$3" manager="$4" gh="$5"
    local data
    data="$(printf '{
        "headless":%s,
        "gitCredentialOAuthLocation":"%s",
        "gitCredentialLibSecretLocation":"%s",
        "gitCredentialManagerLocation":"%s",
        "ghLocation":"%s",
        "gitPagerLocation":"",
        "lessLocation":"",
        "neovimLocation":"",
        "vimLocation":"",
        "sourceTreeLocation":"",
        "openDiffLocation":"",
        "gpgconfigured":false
    }' "$headless" "$oauth" "$libsecret" "$manager" "$gh")"
    "$chezmoi" --config "$tmp/chezmoi.toml" \
        --source "$tmp/source" --destination "$HOME" \
        execute-template --override-data "$data" \
        < "$repo/home/dot_gitconfig.tmpl" > "$GIT_CONFIG_GLOBAL"
}

fill() {
    printf 'protocol=https\nhost=%s\npath=example/repo.git\n\n' "$1" |
        git credential fill
}

assert_gh() {
    local output host
    for host in github.com gist.github.com; do
        output="$(fill "$host")"
        grep -Fxq 'username=fixture' <<< "$output"
        grep -Fxq 'password=synthetic-test-value' <<< "$output"
    done
}

render true '' '' '' "$tmp/gh"
if git config --global --get-all credential.helper; then
    echo 'Unexpected general credential helper for gh-only host' >&2
    exit 1
fi
assert_gh

# Reproduce dacru's drift and validate the targeted workaround.
printf '\n[credential]\n    helper =\n' >> "$GIT_CONFIG_GLOBAL"
if fill github.com >/dev/null 2>&1; then
    echo 'Expected a later empty global helper to reset the list' >&2
    exit 1
fi
git config --global --unset-all credential.helper '^$'
assert_gh

# Headless OAuth must not select a desktop keyring.
render true /fixture/oauth /fixture/libsecret '' "$tmp/gh"
test "$(git config --global --get-all credential.helper)" = \
    "$(printf 'cache --timeout 5184000\noauth -device')"
assert_gh

# Keep detected desktop OAuth and GCM behavior.
render false /fixture/oauth /fixture/libsecret '' "$tmp/gh"
test "$(git config --global --get-all credential.helper)" = \
    "$(printf '/fixture/libsecret\noauth')"
assert_gh
render false '' '' /fixture/manager "$tmp/gh"
test "$(git config --global --get-all credential.helper)" = /fixture/manager
assert_gh

render true '' '' '' ''
if git config --global --get-regexp '^credential\..*helper$'; then
    echo 'Unexpected credential helper on host without helpers' >&2
    exit 1
fi
echo 'Git credential configuration regression tests passed'
