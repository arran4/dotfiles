# Development container (Docker and Podman)

The [Dockerfile](Dockerfile) builds a Debian-based development image with chezmoi-managed dotfiles, CLI tools, coding agents and optional nested container engines.

The image includes the pinned, checksum-verified upstream `ast-grep` CLI (0.51.4) for amd64 and arm64 (`ast-grep --version`). The deprecated `sg` alias is intentionally omitted because it conflicts with the system utility. Docker and Podman use the **same image**: `ghcr.io/arran4/dev-dotfiles-debian:latest`. This page documents image-specific operation and recovery; start with the [root README](../../README.md) for the personal machine bootstrap.

## Start a project

Install the chezmoi-managed host launchers (or inspect their source in [Podman](../../home/dot_local/bin/executable_run-dev-podman.sh) and [Docker](../../home/dot_local/bin/executable_run-dev-docker.sh)), then run one from the project directory:

```sh
cd ~/Documents/Projects/my-project
run-dev-podman.sh
# Alternatively: run-dev-docker.sh
```

New outer containers are **ephemeral by default**, while the per-project home volume and host checkout persist. The usual image is pulled on **each new launch**: `DEV_PULL_MODE` defaults to `always` for published images and `never` for local builds; `missing` accepts a cached image. A stopped persistent container resumes its original image, regardless of new pulls.

For the full list of supported flags, environment variables, defaults and examples, consult:

```sh
man run-dev-podman.sh
man run-dev-docker.sh
```

Common overrides:

```sh
SANDBOX_NAME=another-project run-dev-podman.sh
DEV_DIND=0 run-dev-podman.sh
DEV_PULL_MODE=missing run-dev-podman.sh
run-dev-podman.sh --persist-container
```

The current project directory is normally bind-mounted at `/workspace`; `DEV_WORKSPACE_MODE=volume` makes it an independent named volume, and `--no-workspace-mount` keeps it in the outer writable layer. For a disposable home use `--no-home-volume`. Docker and Podman have **separate** container and volume stores.

The physical current directory is checked before a bind mount is made. Root, home and its ancestors, hidden home paths, other users' home roots, common critical system directories, broad storage roots, and paths containing unsafe mount delimiters are rejected. An unsafe bind request falls back to the container writable layer, with a warning. Explicit volume or container mode is unchanged. These checks prevent accidental broad mounts, not all sensitive-file exposure.

Before restarting a stopped persistent container, the launcher checks its existing /workspace bind mount. A bind is accepted only when the requested mode is bind and its recorded source exactly matches the safe physical current directory. Otherwise startup is refused; preserve any writable-layer data and recreate the outer container explicitly. Existing volumes are not removed.

### Build-cache lifecycle

The project home remains a **persistent named volume**. The default
`DEV_CACHE_MODE=auto` mounts an **anonymous disk-backed volume** at
`/home/user/.cache` when the outer container uses `--rm`. This nested
mount hides existing cache contents without deleting them. Both engines use
a no-copy option. When the outer container is removed, only the anonymous
cache volume is deleted; credentials, settings, sessions, and project data
remain in the named home.

Explicit environment settings direct regenerable caches into that volume:

| Tool | Cache path |
| --- | --- |
| Go compilation | `GOCACHE=/home/user/.cache/go-build` |
| Go module downloads and toolchains | `GOMODCACHE=/home/user/.cache/go-mod` |
| XDG-compliant tools | `XDG_CACHE_HOME=/home/user/.cache` |
| npm and Corepack | `npm_config_cache`, `COREPACK_HOME` |
| pip, uv, Yarn | `PIP_CACHE_DIR`, `UV_CACHE_DIR`, `YARN_CACHE_FOLDER` |
| Flutter/Dart Pub | `PUB_CACHE` |

Old caches such as `~/.go/pkg/mod` and `~/.npm/_cacache` are **not
deleted**. Maven's `~/.m2/repository`, Gradle's `~/.gradle/caches`,
agent-private state/cache directories (including Antigravity onboarding),
and project-local build products such as `node_modules` are not
redirected automatically. Maven repositories can contain locally installed
artifacts, and project-local files may reside on the bind-mounted checkout.

```sh
DEV_CACHE_MODE=auto run-dev-podman.sh        # default, ephemeral if --rm
DEV_CACHE_MODE=ephemeral run-dev-podman.sh   # anonymous even if retained
DEV_CACHE_MODE=persistent run-dev-podman.sh  # original persistent home cache
```

For `--persist-container`, auto uses the persistent home. An explicitly
anonymous volume on a retained container remains until the container is
removed, not until it is stopped. Updating a retained container's mounts
requires recreation; do not remove named home volumes.

The new image entrypoint checks that `~/.cache` is a separate mountpoint,
then corrects **only its mount-root** ownership for the container UID/GID.
This avoids recursive chown of the home or host checkout, and supports
rootless Podman's keep-id mapping as well as Docker. An updated launcher
alone does not install the guard into an old published image: build/release
the new image and verify permissions with
`touch ~/.cache/test && rm ~/.cache/test` before using it heavily.

This anonymous volume is **disk-backed, not tmpfs**. It still consumes
host container-engine storage while builds are running. Relocating Podman's
graphroot to a separate filesystem remains a separate host-side improvement.

### Build the current image locally

Build the development image from the canonical Dockerfile:

```sh
podman build --build-context dotfiles=. \
  -f containers/dev-dotfiles-debian/Dockerfile \
  -t dev-dotfiles-local:dev .
DEV_IMAGE=dev-dotfiles-local:dev run-dev-podman.sh
```

Use `docker build` and `run-dev-docker.sh` for Docker. A custom image must have the seeded-home label: `io.github.arran4.dev-dotfiles.home-seed=1`. Unseeded images are rejected instead of falling back to old agent-specific volume mounts.

## Image release and update

`:latest` follows the newest stable published image, not every commit merged to `main`. A release also publishes version-specific tags; prereleases do not replace `:latest`. A successful CI run or PR merge alone does not publish an image, and an image cached locally will not update without a pull.

When the repository is unchanged but bundled tools need updating, dispatch a fresh patch release and forced rebuild:

```sh
gh workflow run ci.yml --repo arran4/dotfiles --ref main \
  -f mode=release-patch -f force_release=true
```

This prepares a new version tag, then dispatches `publish-tag` to build and publish the image and release assets. It refreshes unpinned downloads by pulling the base image and rebuilding without cache; explicit Dockerfile pins are still honoured. To recover an existing release, dispatch `publish-tag` on the relevant tag and use `force_release=true` if a rebuild is necessary. Old tags run the workflow revision they contain. Existing tags are never overwritten, and older releases cannot move stable aliases backwards.

### Tool version selection

The release refresh above updates packages from Debian stable, NodeSource and GitHub's apt repository, and re-resolves the floating upstream installers. The Dockerfile also exposes build arguments for separately installed tools. A normal build defaults to the current LTS Node.js line (26.x) and the pinned Go 1.27.5 toolchain, rather than Debian's older Go compiler. Go's native toolchain selection still honours a project's requirements.

| Tools | Build arguments | Default |
| --- | --- | --- |
| Debian packages | `DEBIAN_RELEASE` | stable |
| Node.js | `NODE_MAJOR` | 26 (LTS); latest patch from NodeSource |
| Go | `GO_VERSION`, `GO_SHA256_AMD64`, `GO_SHA256_ARM64` | 1.27.5 |
| OpenCode | `OPENCODE_VERSION`, `OPENCODE_SHA256_AMD64`, `OPENCODE_SHA256_ARM64` | 2.6.6 |
| ast-grep | `AST_GREP_VERSION`, `AST_GREP_SHA256_AMD64`, `AST_GREP_SHA256_ARM64` | 0.51.4 |
| Codex, GitLab CLI, chezmoi | `CODEX_RELEASE`, `GLAB_RELEASE`, `CHEZMOI_RELEASE` | latest; explicit release selector supported by the installer |
| Claude, Copilot, Qwen, Playwright CLI | `CLAUDE_CODE_VERSION`, `COPILOT_CLI_VERSION`, `QWEN_CODE_VERSION`, `PLAYWRIGHT_CLI_VERSION` | latest npm release |
| Mini SWE Agent and yq | `MINI_SWE_AGENT_VERSION`, `YQ_VERSION` | unset: current PyPI release |
| Go-installed CLIs | `CLI_PROXY_API_VERSION`, `GOSUBC_VERSION`, `G2_VERSION`, `HEADER_VERSION`, `RNTOCASE_VERSION` | latest published module |
| txtar | `TXTAR_REF` | main (build a checkout; supports tag/branch) |
| Flutter | `FLUTTER_CHANNEL` | stable (can also select a Git tag) |
| Junie | `JUNIE_VERSION` | unset: latest supported installer release; accepts upstream build/version ID |
| Antigravity | official installer | latest; its installer does not advertise a version selector |

When changing a native archive version (Go, OpenCode, ast-grep), supply the matching published SHA-256 for **both** architectures. A mismatch fails the build. GitLab CLI validates the downloaded distribution package against the selected release's checksum list. The other upstream installers/package managers retain their own resolution and integrity rules. This is not a fully reproducible image: released package contents and floating selectors advance over time. The startup MOTD and build logs expose installed versions.

To upgrade a **disposable** seeded sandbox: back up important files in its home volume, exit, then rerun the launcher with the same project name to pull the current image. The named home volume remains. To upgrade a **persistent** outer container: first back up writable-layer-only data, stop and remove **only the outer container** (never use `--volumes`), then relaunch. Restarting a retained container cannot change its image, mounts, timezone or privileges. Validate the new home before removing backups.

## Persistence

| Path or resource | Default lifecycle |
| --- | --- |
| Outer `dev-agent-<name>` container | Disposable (`--rm`); retained when `DEV_CONTAINER_PERSIST=1` |
| `/home/user` | Named `dev-agent-<name>-project-home` volume on seeded images |
| `/workspace` | Host checkout bind mount; optionally a named `-workspace` volume |
| Nested `/var/lib/docker` | Outer writable layer; `-docker` volume only with `DEV_DIND_PERSIST=1` |
| Nested Podman data | Optional `-podman` volume with `DEV_PODMAN_PERSIST=1` |
| `/usr/local/share/dev-dotfiles-debian/home-seed.tar` | Prepared home archive in the image, outside the mounted home |
| `~/.dev-dotfiles-seed-version` | Last successfully applied seed version for the current home |

The Dockerfile applies chezmoi when building and archives the prepared home separately. For a new seeded volume, `DEV_HOME_VOLUME_INIT=1` initializes it; later image versions overlay matching seeded files. An unchanged seed is a no-op, and absent files are not removed. Known Codex, Antigravity, GitHub/GitLab session files and shell history are excluded from seed upgrades, but **other locally edited dotfiles or secrets could be overwritten**. The marker only advances after successful extraction. The initializer cannot verify that `/home/user` is a safe named volume: **never mount the host home there**.

Old volumes and credentials are never deleted or imported automatically.
Recover any logins still held in old volumes into the new seeded home,
then verify authentication before retiring the old storage.

## Security and nested engines

Both launchers default to `DEV_DIND=1` (Docker-in-Docker with a private daemon), which makes the **outer container privileged**. Rootless host Podman constrains that privilege differently from rootful Docker; neither should be treated as an untrusted-code isolation boundary without reviewing privileges and mounts. Use `DEV_DIND=0` when Docker-in-Docker is unnecessary.

Nested rootless Podman defaults to `DEV_PODMAN_SECURITY=nested`, requiring host `/dev/fuse`. `unconfined` relaxes AppArmor; `privileged` broadens access; `off` removes nested-Podman setup. No launcher mounts the host Docker or Podman daemon socket. **Do not mount the host credential directories or container-engine sockets into an unrestricted agent environment.**

With DIND enabled, `DEV_DIND_PERSIST=1` retains its images in a separate named `-docker` volume; otherwise its image store disappears with a disposable outer container. A local smoke check for the nested daemon is `docker info` inside the running sandbox. Launcher startup also reports effective engine settings and versions. Changes to creation-time permissions require recreating a persistent outer container.

## Authentication

Each seeded project home stores GitHub CLI configuration under `~/.config/gh`. Prefer one credential model for each sandbox:

```sh
# Interactive web/device login
gh auth login -h github.com -w -p https
gh api /user --jq .login

# Or inject GH_TOKEN / GITHUB_TOKEN in the container's environment
# (do not echo them or commit them)
```

Environment tokens override stored web/device credentials, with `GH_TOKEN` taking precedence over `GITHUB_TOKEN`. For an existing stored OAuth login that requires additional scope, `gh auth refresh -h github.com -s workflow` is supported; it does not refresh environment tokens.

To diagnose without exposing credentials:

```sh
gh api /user --jq .login
gh api /rate_limit --jq '{core: .resources.core, graphql: .resources.graphql}'
gh auth status -h github.com --json hosts
```

A failed `gh auth status` is not itself proof that credentials expired. Distinguish 401 from rate limits (403/429), DNS/TLS and upstream failures. Avoid unnecessary reauthorization across many project homes. Do not print `gh auth token`, `hosts.yml` or raw HTTP traces. Shared auth volumes expose the same permissions to all participating agents; sharing the whole seeded home is more intrusive still. See [GitHub CLI authentication](https://cli.github.com/manual/gh_auth_login) and [environment tokens](https://cli.github.com/manual/gh_help_environment).

## Coding agents and local AI

The image includes Codex, Antigravity (`agy`), OpenCode, Claude Code, GitHub Copilot CLI, Qwen and Mini SWE Agent, plus common CLI build tools (Go, Java, Python, Node, Flutter, Git, `gh`, `glab`, tmux, Vim/Neovim, Podman, Docker, ShellCheck and more). GitHub Copilot now uses the supported `@github/copilot` package and the `copilot` command; the older unsupported `@githubnext/github-copilot-cli` package is no longer installed. `github-copilot-cli` remains a compatibility command that invokes the current CLI, not an emulation of the old subcommands or authentication flow. Hyprland/KDE desktop tools, `difftastic` and `zellij` are not part of the image.

**Codex:** A fresh image-seeded `~/.codex/config.toml` sets model `gpt-6.1-sol` at high reasoning effort with `approval_policy = "never"` and `sandbox_mode = "danger-full-access"`. That disables the inner approval/sandbox mechanisms: **the outer container's trust boundary and mount choices matter**. The TUI defaults to normal scrollback (`alternate_screen = "never"`) and raw transcript output; modify `~/.codex/config.toml` or use `/raw` if desired. Existing user config is preserved on initial skeleton creation; seed updates have the caveats above.

**Antigravity:** Settings live under `~/.gemini/antigravity-cli/`. Each
startup sets the `model` property to `Orchestrator (Neon)`, including for
existing homes. Other JSON settings and credentials are left intact.
Changing `/model` takes effect until the next start. Invalid or symlink-backed
settings fail safely. New entrypoint code requires pulling a new image and
recreating the outer container, retaining the named home volume.

### OpenCode server mode and GPU access

The development image installs the official, checksum-verified OpenCode V2.6.6 native CLI (amd64 baseline or arm64), with the upstream `opencode2` alias. It uses the same initialization, project home, workspace and private nested Docker daemon as the interactive shell. A fresh 2.6-series browser profile may show **Connect to a server**; use the server's pairing link or its password option instead of assuming HTTP authentication completes the web client's connection.

```sh
cd ~/src/project
run-opencode-podman.sh
run-opencode-docker.sh --local --gpu
run-dev-podman.sh --opencode
DEV_DIND=1 DEV_DIND_PERSIST=1 run-dev-podman.sh --opencode
DEV_OPENCODE_BIND=127.0.0.1 run-dev-podman.sh --opencode
run-dev-podman.sh --opencode --gpu
run-dev-docker.sh --opencode --gpu
```

The `run-opencode-podman.sh` and `run-opencode-docker.sh` convenience commands execute the corresponding `run-dev-*.sh --opencode` launcher and forward its options and environment. `--local` and `--no-workspace` remain supported aliases. They now use the full development image, including its normal project-home and Docker storage policies. The Podman wrapper still rejects running as root. Noninteractive server launches do not allocate a terminal.

Previously the standalone Podman launcher stored sessions in `opencode-data-<sha256-of-physical-path>` or `opencode-data-empty` volumes. These old volumes remain intact but are not automatically attached or migrated; the new launcher uses the development project home's OpenCode data directory. Back up the old volume and the destination project home before any manual migration, with both servers stopped. Do not remove the old volume merely to upgrade. Existing development project naming and fixed port conflicts still apply.

The server runs in the foreground on port 4096, published on all IPv4 host interfaces unless DEV_OPENCODE_BIND=127.0.0.1. OPENCODE_PASSWORD is optional: OpenCode generates a fresh password at startup and prints it when unset or empty. Treat output as sensitive. For public WAN access use a VPN or TLS reverse proxy; do not forward plaintext HTTP directly. The existing project home persists OpenCode config and sessions; no host credential directories or engine sockets are added. A retained container must be recreated to change entrypoint mode, GPU, ports, password override or networking; retain named volumes. Check readiness with `curl -u opencode http://127.0.0.1:4096/api/info` (prompts for password).

#### Optional local web preferences

The OpenCode web UI stores its preferences in browser localStorage, independently of the container and Ollama provider configuration. To opt into the dotfiles defaults, install [the document-start userscript](../../home/dot_local/share/opencode/web-defaults.user.js) in a userscript manager (e.g. Violentmonkey) once per browser profile, after applying dotfiles (local copy: `~/.local/share/opencode/web-defaults.user.js`). It runs only on HTTP loopback port 4096. No browser extension is installed automatically. The script must run before OpenCode first initializes its settings on that origin; existing settings are left untouched. Browser origins such as localhost and 127.0.0.1 have independent storage.

The script records only eight changes from the production v2.4.5 web defaults: show turn diffs, queue follow-ups, tab groups, shared side panel, vertical tabs, auto-approve permissions, agent notifications and error notifications. **Auto-approval applies to new web settings for all projects on that origin; install this script only for trusted local development containers.** It is not a server-wide permission override. You can change any preference in the UI afterwards without the script resetting it. The script does not export or import model selection, credentials, server connections, project state or sessions. Existing container configuration, including Ollama provider injection, is unchanged. OpenCode 2.6.6 migrates the seeded legacy `settings.v3` values into its newer `opencode.global.dat:settings.v3` browser key; the eight values were verified in a fresh local browser profile. Recheck the storage key and factory defaults on future upgrades.

Podman uses pasta TCP forwarding to reach host-loopback Ollama at http://127.0.0.1:11434/v1, including for the interactive shell. Docker server mode adds host.docker.internal via host-gateway; host Ollama must listen on an address reachable from the Docker bridge (restrict access with a firewall). DEV_OLLAMA_BASE_URL overrides either default. V2 automatically discovers compatible models; the old exact image-seeded V1 config is migrated, while modified configs and JSONC are left alone. The default denies build-agent subagents as in the standalone launcher. Further settings can be configured in the persistent project home.

GPU access is independent of host Ollama: it is off by default. `--gpu` or DEV_GPU=all requests NVIDIA CDI devices with Podman (host NVIDIA Container Toolkit/CDI configuration, crun and suitable device permissions required) or Docker's --gpus all (host NVIDIA runtime required). This gives the outer development container GPU access, not automatic GPU access to nested Docker children; those require their own runtime configuration. Validate actual GPU workloads on the host. Private nested Docker continues to work as before, with its existing privileged-mode caveat.

The host launchers accept `-- command [args...]` to run an explicit command after common image initialization instead of opening zsh:

```sh
run-dev-podman.sh -- codex resume
run-dev-docker.sh -- agy --continue
```

Arguments are passed verbatim. Omit the command to use the normal shell. Explicit commands cannot be combined with OpenCode server mode, and an existing retained container cannot be restarted with a replacement command. Use the engine's explicit exec operation or recreate the outer container without deleting named volumes. The image must support explicit entrypoint commands.

### Image-managed agent skills and browser

`agent-skills/<name>/SKILL.md` is the source for managed Codex and Antigravity skills. Codex receives image-owned skills under `/etc/codex/skills`; Antigravity syncs them to `~/.gemini/antigravity-cli/skills` without overwriting modified or unrelated user skills. Removed image skills are not automatically deleted from persistent homes. Updating Codex's image-owned skills requires a new image; inspect `/skills` inside a running agent, not just the filesystem.

The image also ships `playwright-cli` with a shared headless Chromium shell, intended for automation. Headed operation needs additional GUI support. The smoke test verifies a local fixture without requiring a public website.

### Additional project CLIs

The image installs Go-built `gosubc`, `g2`, `header`, and `rntocase` at their latest published module versions by default (or explicit versions via the build arguments above), with `GOBIN=/usr/local/bin` and `GOTOOLCHAIN=auto`. This is intentionally not reproducibly pinned: `@latest` may change between builds and lag source branches. The Dockerfile logs resolved build information.

`txtar` is built from the latest main-branch source by default (`TXTAR_REF` can select a tag or branch) instead, because its current module path does not match the public GitHub import path. It records the Git revision and runs a smoke test for archive commands. These installed executables are distinct from agent skills.

## Verification

From the repository root:

```sh
sh containers/dev-dotfiles-debian/test-home-volume.sh
sh containers/dev-dotfiles-debian/test-launchers.sh
sh containers/dev-dotfiles-debian/test-cache-volume-init.sh
sh containers/dev-dotfiles-debian/test-agent-skills.sh
sh containers/dev-dotfiles-debian/test-release-clis.sh
sh containers/dev-dotfiles-debian/test-playwright.sh
sh -n home/dot_local/bin/executable_run-dev-podman.sh
sh -n home/dot_local/bin/executable_run-dev-docker.sh
```

These scripts exercise seeded homes, lifecycle decisions, agent skills, installed CLIs and browser setup. They are not a substitute for live host engine, credential and upgrade tests. In particular, check mounts, UID/GID 1000:1000, DIND security, auth survival and published-image labels before destroying or replacing an existing sandbox.
