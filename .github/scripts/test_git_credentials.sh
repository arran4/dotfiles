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

cat > "$tmp/glab fixture" <<'MOCK'
#!/bin/sh
set -eu
if [ "$*" = 'config get client_id --host gitlab.arran.net.au' ]; then
    test "$GLAB_CHECK_UPDATE" = false
    test "$GLAB_NO_PROMPT" = true
    case "${MOCK_GLAB_ID:-}" in
        configured) printf 'fixture-application-id\n' ;;
        blank) printf ' \n' ;;
        *) printf 'fixture-private-error\n' >&2; exit 1 ;;
    esac
    exit 0
fi
test "$*" = 'auth git-credential get'
input=$(cat)
printf '%s\n' "$input" | grep -Fxq 'host=gitlab.arran.net.au'
# GLab supplies its configured username and rejects any different one
# requested by Git, as in its auth git-credential implementation.
account="${MOCK_GLAB_USER:-fixture-glab-user}"
requested=$(printf '%s\n' "$input" | sed -n 's/^username=//p')
[ -z "$requested" ] || [ "$requested" = "$account" ] || exit 1
printf 'username=%s\npassword=synthetic-glab-value\n' "$account"
MOCK
chmod +x "$tmp/glab fixture"

render() {
    local headless="$1" oauth="$2" libsecret="$3" manager="$4" gh="$5" glab="${6:-}"
    local data
    data="$(printf '{
        "headless":%s,
        "gitCredentialOAuthLocation":"%s",
        "gitCredentialLibSecretLocation":"%s",
        "gitCredentialManagerLocation":"%s",
        "ghLocation":"%s",
        "glabLocation":"%s",
        "gitPagerLocation":"",
        "lessLocation":"",
        "neovimLocation":"",
        "vimLocation":"",
        "sourceTreeLocation":"",
        "openDiffLocation":"",
        "gpgconfigured":false
    }' "$headless" "$oauth" "$libsecret" "$manager" "$gh" "$glab")"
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

# Prefer glab for the self-hosted instance, without affecting gh or Gist.
for headless in true false; do
    render "$headless" /fixture/oauth /fixture/libsecret '' "$tmp/gh" "$tmp/glab fixture"
    output="$(fill gitlab.arran.net.au)"
    grep -Fxq 'username=fixture-glab-user' <<< "$output"
    grep -Fxq 'password=synthetic-glab-value' <<< "$output"
    assert_gh
done
render false '' '' /fixture/manager "$tmp/gh" "$tmp/glab fixture"
output="$(fill gitlab.arran.net.au)"
grep -Fxq 'password=synthetic-glab-value' <<< "$output"
assert_gh

# Authentication identity comes from GLab, not a username in the template.
output="$(MOCK_GLAB_USER=another-fixture-user fill gitlab.arran.net.au)"
grep -Fxq 'username=another-fixture-user' <<< "$output"
grep -Fxq 'password=synthetic-glab-value' <<< "$output"
# Reproduce the original configuration's failure with the faithful helper.
git config --global credential.https://gitlab.arran.net.au.username oauth2
if fill gitlab.arran.net.au >/dev/null 2>&1; then
    echo 'Expected GLab to reject a forced mismatched username' >&2
    exit 1
fi
git config --global --unset credential.https://gitlab.arran.net.au.username
output="$(fill gitlab.arran.net.au)"
grep -Fxq 'username=fixture-glab-user' <<< "$output"

# A repository-local helper reset (as used by etckeeper) remains authoritative.
git init -q "$tmp/local-repo"
git -C "$tmp/local-repo" config --local --add credential.helper ''
git -C "$tmp/local-repo" config --local --add credential.helper "!\"$tmp/glab fixture\" auth git-credential"
output="$(cd "$tmp/local-repo" && fill gitlab.arran.net.au)"
grep -Fxq 'password=synthetic-glab-value' <<< "$output"

# A local override created after rendering must work without re-rendering.
render true '' '' '' "$tmp/gh"
cat > "$tmp/local-gh" <<'MOCK'
#!/bin/sh
cat >/dev/null
printf 'username=local-fixture\npassword=synthetic-local-value\n'
MOCK
chmod +x "$tmp/local-gh"
git config --file "$HOME/.gitconfig.local" --replace-all 'credential.https://github.com.helper' ''
git config --file "$HOME/.gitconfig.local" --add 'credential.https://github.com.helper' "!$tmp/local-gh"
output="$(fill github.com)"
grep -Fxq 'password=synthetic-local-value' <<< "$output"
render true '' '' '' "$tmp/gh"
output="$(fill github.com)"
grep -Fxq 'password=synthetic-local-value' <<< "$output"
output="$(fill gist.github.com)"
grep -Fxq 'password=synthetic-test-value' <<< "$output"
rm "$HOME/.gitconfig.local"
assert_gh

# Without glab, retain the existing GCM PAT configuration.
render false '' '' /fixture/manager "$tmp/gh"
test "$(git config --global --get 'credential.https://gitlab.arran.net.au.gitLabAuthModes')" = pat
if git config --global --get-all 'credential.https://gitlab.arran.net.au.helper'; then
    echo 'Unexpected GitLab helper on host without glab' >&2
    exit 1
fi

render true '' '' '' ''
if git config --global --get-regexp '^credential\..*helper$'; then
    echo 'Unexpected credential helper on host without helpers' >&2
    exit 1
fi
# Render the login probe and check success, missing/blank IDs, and the environment override.
"$chezmoi" --config "$tmp/chezmoi.toml" \
    --source "$tmp/source" --destination "$HOME" \
    execute-template --override-data "$(printf '{"glabLocation":"%s"}' "$tmp/glab fixture")" \
    < "$repo/home/.chezmoitemplates/glab-setup-check.tmpl" > "$tmp/glab-check"
unset GITLAB_CLIENT_ID
test -z "$(MOCK_GLAB_ID=configured sh "$tmp/glab-check")"
for mode in blank missing; do
    output="$(MOCK_GLAB_ID="$mode" sh "$tmp/glab-check" 2>&1)"
    grep -Fq 'GitLab OAuth Application ID not configured' <<< "$output"
    if grep -Fq 'fixture-private-error' <<< "$output"; then
        echo 'glab probe leaked private output' >&2
        exit 1
    fi
done
test -z "$(GITLAB_CLIENT_ID=fixture-override MOCK_GLAB_ID=missing sh "$tmp/glab-check")"
echo 'Git credential configuration regression tests passed'
