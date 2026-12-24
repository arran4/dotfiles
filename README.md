# arran4 dotfiles

My personal [chezmoi](https://www.chezmoi.io/)-managed dotfiles and machine-bootstrap notes. I have been configuring Linux and related systems since roughly **2004**; the public Git repository begins later because I intentionally started a fresh history rather than publish older commits containing private keys or other secrets. The visible Git history is therefore not a complete history of the configuration.

This is primarily a reference for future me, with working examples and some interesting configuration choices for anyone browsing. Some files are old, some are machine-specific, and not every tracked application is part of my current setup.

## Bootstrap

I normally install the programs I want *before* applying the dotfiles: chezmoi templates detect which executables and features are available, so the installed toolchain affects the generated configuration. Use the platform package manager for the initial tools, then:

```sh
chezmoi init arran4
chezmoi diff
chezmoi apply
```

For an unattended install, `chezmoi init --apply arran4` combines the final steps. The source root is `home/` (see `.chezmoiroot`); `home/.chezmoi.toml.tmpl` handles OS-aware prompts and executable discovery, `home/.chezmoitemplates/` shares shell configuration, and `home/.chezmoiscripts/` contains first-run and update hooks. When the configuration template changes, rerun `chezmoi init --apply arran4`.

The [release ZIP](https://github.com/arran4/dotfiles/releases) is a CI-rendered chezmoi archive, **not** a portable replacement for a per-machine init: it may contain configuration values generated on the CI runner. Use the source and chezmoi for a new machine.

### Machine-local configuration

Sensitive and machine-only settings normally stay outside the shared repository unless I intentionally commit them. Chezmoi can generate `~/.gitconfig.local` with the configured user identity; the main Git template also conditionally includes local Git overrides under `~/.config/git/config.local`, `~/.local/share/git/config.local` and `~/.gitconfig.d/config.local`. Keep credentials and individual host details local.

For Hyprland, the Lua configuration loads `local.lua` if present, then checks hostname-derived modules such as `local_desktop2.lua` and `local_x1linux.lua`. Those committed examples contain display configuration; a private local override should not accidentally mask one. SSH identities and other private host configuration are deliberately handled differently. Review template and ignore rules before adding new machine-specific data.

## Applications I reinstall

My Flatpak selections are an install reference, not an exhaustive inventory of what is active today. The existing Flathub command is system-scoped; the separate FlatPark commands below are intentionally per-user. I have not normalised those scopes.

```sh
flatpak install -y flathub \
  app.authpass.AuthPass \
  com.bitwarden.desktop \
  com.dropbox.Client \
  com.google.Chrome \
  com.rustdesk.RustDesk \
  com.spotify.Client \
  com.valvesoftware.Steam \
  im.fluffychat.Fluffychat \
  im.nheko.Nheko \
  im.riot.Riot \
  io.anytype.anytype \
  io.ente.auth \
  io.github.martinrotter.rssguard \
  io.github.picocrypt.Picocrypt \
  net.mkiol.SpeechNote \
  net.werwolv.ImHex \
  org.kde.drawy \
  org.kde.marknote \
  org.libreoffice.LibreOffice \
  org.localsend.localsend_app \
  org.mozilla.firefox \
  org.mozilla.thunderbird \
  org.signal.Signal
```

FlatPark is used here **only to install Beeper**, separately from the system-wide Flathub applications above. Register the per-user FlatPark remote **once** (subsequent runs with `--if-not-exists` are safe):

```sh
flatpak --user remote-add \
  --if-not-exists \
  --no-enumerate \
  --no-use-for-deps \
  flatpark \
  https://dl.flatpark.org/flatpark.flatpakrepo
```

Install Beeper from that remote:

```sh
flatpak --user install flatpark com.automattic.Beeper
```

Hyprland uses `beeper-launch` for `Super+B` and session autostart. The launcher prefers the per-user FlatPark build and temporarily falls back to an installed `beeper-appimage`, `beeper`, or `~/bin/beeper` AppImage. Chezmoi warns if FlatPark Beeper is missing; see `man beeper-launch` for diagnostics.

Keybase is available on Gentoo from [arrans_overlay](https://github.com/arran4/arrans_overlay/tree/main/app-crypt/keybase-bin): `sudo emerge -av app-crypt/keybase-bin`. Accept the testing keyword if Portage requires it. `Super+Shift+B` opens `special:keybase`, starting the GUI and KBFS on demand. It does not start from the Hyprland session hook. Keybase may create its own XDG login autostart file on first launch; the on-demand launcher requests `keybase ctl autostart --disable` after startup. If needed, repeat that command after the first launch has completed. Existing independently enabled systemd user units are not changed.

FlatPark's Beeper application ID is `com.automattic.Beeper` (case-sensitive; **Automattic** with two `t`s). Its Freedesktop runtime is supplied through Flathub, which may also need to be configured **per user** even if system-wide Flathub is already installed. The `--no-enumerate` and `--no-use-for-deps` flags prevent general application discovery and automatic dependency resolution through FlatPark. The other listed applications remain system-wide Flathub installs.

### Development tools

I prefer **Zsh** for interactive shells, **tmux** for terminal sessions, Git and Go tooling, with Vim/Neovim configuration retained. Bash and Fish are also configured but are not equivalent personal preferences. A few useful package-manager commands for bootstrapping:

| System | GitHub and GitLab CLIs |
| --- | --- |
| Gentoo | `sudo emerge dev-util/github-cli dev-util/gitlab-cli` |
| Debian/Ubuntu | Install `gh` via [GitHub CLI's packaging instructions](https://github.com/cli/cli/blob/trunk/docs/install_linux.md); `sudo apt install glab` |
| Arch | `sudo pacman -S github-cli glab` |
| macOS | `brew install gh glab` |

On POSIX systems, a full `chezmoi apply` sets `gh config set expiring_credentials enabled` for the `arran` and `root` accounts when the detected GitHub CLI is [2.103 or newer](https://github.com/cli/cli/releases/tag/v2.103.0). This preserves the current Git helper configuration, does not sign in, and does not convert existing credentials. Version 2.108 and later already prefer expiring credentials for new sign-ins. Other accounts, alternate `GH_CONFIG_DIR` profiles and non-home destinations are left alone; configure dedicated Portage or service credentials separately in their own account. Use `gh config get expiring_credentials` to inspect the preference locally.

For the self-hosted GitLab instance, the Git template prefers `glab auth git-credential` when glab is detected, otherwise retaining the existing generic helper configuration. Authenticate as the account that runs Git; a root login does not authenticate an ordinary user. For device authentication, create a non-confidential OAuth application with device authorization enabled, configure its application ID locally with `glab config set client_id APPLICATION_ID -g --host gitlab.arran.net.au`, then run `glab auth login --hostname gitlab.arran.net.au --git-protocol https --device`. Use separate applications per machine and never commit client IDs, tokens or glab credential files. If glab is installed but not authenticated, authenticate it before using Git, or use a local Git configuration override to select a different helper. On POSIX hosts, chezmoi init and interactive Bash/Zsh login warn when the local OAuth application ID cannot be read; the check does not verify authentication, contact GitLab, display the ID, or require it for PAT-based login. For root-operated repositories such as etckeeper, configure and test credentials separately as root, including from a system service; chezmoi does not manage their repository-local config.

Other occasional installs: `go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@latest` and [Git Credential Manager](https://github.com/git-ecosystem/git-credential-manager). The development image bundles its own tools.

## My development containers

The `run-dev-podman.sh` and `run-dev-docker.sh` launchers use `ghcr.io/arran4/dev-dotfiles-debian:latest`, normally pulling the latest published image and preparing a project-specific home and workspace. Run either launcher from a project directory:

```sh
cd ~/Documents/Projects/example
run-dev-podman.sh
# or: run-dev-docker.sh
```

The outer container is ephemeral by default; named home/workspace volumes can persist between runs. **Docker-in-Docker is enabled by default and causes a privileged outer container.** To omit nested Docker when it is unnecessary, set `DEV_DIND=0`; review the remaining nested-Podman security mode as well. Do not treat this as an isolation boundary for untrusted agents without examining the settings.

See `man run-dev-podman.sh` and `man run-dev-docker.sh` for options and environment variables. The [development container guide](containers/dev-dotfiles-debian/README.md) covers image building, upgrades, auth, persistent volumes and further operating details.

## CI and release credentials

The repository has a GitHub Actions pipeline for checks, tag-based releases, GitHub Release archives and GHCR development images. For the documented modes, recovery procedures, required token permissions and a **key/secret inventory checklist**, see `man dotfiles-ci` (section 7) or [the CI workflow](.github/workflows/ci.yml).

The current workflow uses GitHub's per-run `GITHUB_TOKEN`; it does not embed pipeline secrets in this repository. When setting up a fresh repository or recovering CI, also review Actions permissions, GitHub-hosted secrets and variables, environment settings, deploy/signing keys where applicable, package access, and tag protections. Those settings **do not follow a Git clone**. Never place secret values in documentation or generated config.

## Useful commands and configurations

Many custom helpers are installed in `~/.local/bin`, with local manuals in `~/.local/share/man/man1`. The command name is the man-page name:

| Command | Purpose |
| --- | --- |
| `gh-pr.sh` | Interactive branch, commit, push and PR flow |
| `gh-release.sh` | Compute and push a release tag; GitHub Actions does the publishing |
| `extract.sh`, `compress.sh` | File archive helpers |
| `copy-song-url.sh`, `songmean.sh` | Playback metadata and sharing/search helpers |
| `whatsmyip.sh` | External IPv4/IPv6 addresses |
| `hypr-cheatsheet`, `hypr-cycle-layout`, `set-wallpaper` | Hyprland desktop helpers |
| `cliphist-daemon.sh`, `codex-notify` | Clipboard and coding-agent hooks |

For detailed usage, e.g.:

```sh
man gh-pr.sh
man gh-release.sh
man run-dev-podman.sh
man hyprland-keys
man dotfiles-ci
```

The last command opens the full Hyprland keyboard reference. Quick reminders: `Super+Return` opens a terminal; `Super+G` enters group-management mode; `Super+/` opens the runtime cheatsheet; and `Super+Shift+S` is a conditional Caelestia screenshot binding. The full manual includes fallback and conditional shortcuts. The active bindings are best checked with `hypr-cheatsheet` or `hyprctl binds -j`.

## Notes and history

Caelestia Shell is installed by the system package manager, not an old chezmoi-managed Git checkout under `~/.config/quickshell`; personal settings remain under `~/.config/caelestia`. Inspect Git history if recovering an older checkout. The repository retains examples of earlier tools and OS configurations even where they are no longer current.

The public history does not cover my earlier Linux configuration period: it was restarted to avoid publishing sensitive historical commits. A more detailed chronology can be reconstructed from separate personal historical notes without importing those records into this repository.
